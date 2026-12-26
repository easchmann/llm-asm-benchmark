.section .text
.global bicg
.type bicg, @function
# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
bicg:
    # Prologue: save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments (System V AMD64 ABI):
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+48] = r
    movq %rdi, %r10        # r10 = m
    movq %rsi, %r11        # r11 = n
    movq %rdx, %r12        # r12 = A
    movq %rcx, %r13        # r13 = s
    movq %r8, %r14         # r14 = q
    movq %r9, %r15         # r15 = p
    movq 48(%rsp), %rbp    # rbp = r

    # 1. Compute q = A * p
    # q has n elements, A is n x m (row-major)
    # r14 = q (output), r12 = A, r15 = p (input), r10 = m, r11 = n
    xorq %rax, %rax        # row index i = 0
    testq %r11, %r11       # if n == 0, skip (but n >= 1 per spec)
    jz 2f

1:  # Loop over rows i = 0 to n-1
    # Address of A[i] = r12 + i * m * 8
    leaq (%r12,%rax,8), %rdi   # rdi = A + i*m (since m in r10, but we need i*m*8)
    # Actually: A[i*m + j] => base = r12 + i*m*8. r10 = m.
    # rdi = r12 + rax * r10 * 8
    imulq %r10, %rax
    leaq (%r12,%rax,8), %rdi
    movq %rax, %rsi            # save i
    # Now compute dot product of A[i] (length m) and p (length m)
    # rdi = A[i], r15 = p, r10 = m
    xorq %rax, %rax            # element index j = 0
    xorpd %xmm0, %xmm0         # accumulator = 0
    testq %r10, %r10
    jz 3f

    # Vectorized loop: process 2 doubles per iteration (SSE2)
    shrq $1, %r10              # r10 = m/2
    jz 3f

2_loop_vec:
    movupd (%rdi,%rax,8), %xmm1    # load 2 doubles from A[i] + j
    movupd (%r15,%rax,8), %xmm2    # load 2 doubles from p + j
    mulpd %xmm2, %xmm1
    addpd %xmm1, %xmm0
    addq $2, %rax
    decq %r10
    jnz 2_loop_vec

    # Remainder if m is odd
    movq %rsi, %r10            # restore original m
    testb $1, %r10b
    jz 3f
    movsd (%rdi,%rax,8), %xmm1
    mulsd (%r15,%rax,8), %xmm1
    addsd %xmm1, %xmm0

3:  # Horizontal add of xmm0 (sum of 2 doubles)
    movapd %xmm0, %xmm1
    unpckhpd %xmm0, %xmm1      # xmm1 = high64(xmm0)
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r14,%rsi,8) # store q[i]

    movq %rsi, %rax            # restore i
    incq %rax
    cmpq %r11, %rax
    jne 1b

2:  # 2. Compute s = A^T * r
    # s has m elements. s[j] = sum_i A[i*m + j] * r[i]
    # r13 = s (output), r12 = A, rbp = r (input), r10 = m, r11 = n
    # Initialize s to zero
    xorq %rax, %rax
    testq %r10, %r10
    jz 9f
    xorpd %xmm0, %xmm0
init_s_loop:
    movapd %xmm0, (%r13,%rax,8)
    addq $2, %rax
    cmpq %r10, %rax
    jne init_s_loop

    # Loop over rows i = 0 to n-1
    xorq %rax, %rax            # i = 0
    testq %r11, %r11
    jz 9f

4:  # Load r[i]
    movsd (%rbp,%rax,8), %xmm5 # xmm5 = r[i] (broadcast later)
    # Address of A[i] = r12 + i * m * 8
    imulq %r10, %rax           # rax = i * m
    leaq (%r12,%rax,8), %rdi   # rdi = A[i]
    movq %rax, %rsi            # save i*m
    # Vectorized loop over j, 2 doubles at a time
    movq %r10, %rcx
    shrq $1, %rcx              # rcx = m/2
    jz 5f
    movapd %xmm5, %xmm4        # broadcast r[i] to xmm4 (low and high)
    unpcklpd %xmm5, %xmm4      # xmm4 = {r[i], r[i]}

6_loop_vec:
    movupd (%rdi), %xmm1       # load A[i][j], A[i][j+1]
    mulpd %xmm4, %xmm1         # multiply by r[i]
    addpd (%r13), %xmm1        # add to s[j], s[j+1]
    movapd %xmm1, (%r13)       # store back
    addq $16, %rdi             # advance A[i] pointer by 2 doubles
    addq $16, %r13             # advance s pointer by 2 doubles
    decq %rcx
    jnz 6_loop_vec

    # Remainder if m is odd
    movq %r10, %rcx
    testb $1, %cl
    jz 7f
    movsd (%rdi), %xmm1
    mulsd %xmm5, %xmm1
    addsd (%r13), %xmm1
    movsd %xmm1, (%r13)

7:  # Restore s pointer to start
    subq %rsi, %r13            # r13 = s base
    movq %rsi, %rax            # restore i*m
    movq %r11, %rcx            # n (loop counter)
    incq %rax                  # i = i + 1? Wait, rax = i*m, need i.
    # Better: keep i in a separate register.
    # Let's restructure: use rsi for i.
    # We used rax for i*m, rsi saved i*m. Let's use rbx for i.
    jmp 8f                     # jump to loop increment

    # Re-do the loop with proper index handling
    # Actually, let's rewrite this part cleanly.
    # We'll use rbx for row index i.
    # But we already used rbx (callee-saved). We saved it at start.
    # We can use rbx now.

    # Let's restart the s computation with better register allocation.
    # Registers available: rax, rcx, rdx, rsi, rdi, r8-r11 (but r10,r11,r12,r13,r14,r15 used)
    # r10=m, r11=n, r12=A, r13=s, r14=q, r15=p, rbp=r.
    # Free: rax, rbx, rcx, rdx, rsi, rdi, r8, r9.
    # Use rbx for i.

    # --- Re-init s to zero ---
    xorq %rax, %rax
    xorpd %xmm0, %xmm0
    testq %r10, %r10
    jz 9f
init_s_loop2:
    movapd %xmm0, (%r13,%rax,8)
    addq $2, %rax
    cmpq %r10, %rax
    jne init_s_loop2

    # --- Loop i = 0 to n-1 ---
    xorq %rbx, %rbx            # i = 0
    testq %r11, %r11
    jz 9f

4_main:
    movsd (%rbp,%rbx,8), %xmm5 # r[i]
    imulq %r10, %rbx           # rbx = i * m
    leaq (%r12,%rbx,8), %rdi   # rdi = A + i*m
    # broadcast r[i]
    movapd %xmm5, %xmm4
    unpcklpd %xmm5, %xmm4      # xmm4 = {r[i], r[i]}

    movq %r10, %rcx
    shrq $1, %rcx              # m/2
    jz 5_rem
6_vec:
    movupd (%rdi), %xmm1
    mulpd %xmm4, %xmm1
    addpd (%r13), %xmm1
    movapd %xmm1, (%r13)
    addq $16, %rdi
    addq $16, %r13
    decq %rcx
    jnz 6_vec

5_rem:
    testb $1, %r10b
    jz 7_next
    movsd (%rdi), %xmm1
    mulsd %xmm5, %xmm1
    addsd (%r13), %xmm1
    movsd %xmm1, (%r13)

7_next:
    # Restore r13 to base of s
    subq %r10, %r13            # r13 -= m*8? Wait, we advanced r13 by m*8 bytes total.
    # In vec loop: addq $16, %r13 per 2 elements. Total added = (m/2)*16 = m*8.
    # In rem: addq $8? No, we didn't advance r13 in rem, we used (%r13) which is s[j].
    # Actually in rem, (%r13) points to s[m-1] if m odd? Let's check.
    # After vec loop, r13 advanced by m*8 (if m even) or (m-1)*8 (if m odd).
    # Then rem uses (%r13) which is correct for last element.
    # But we need to reset r13 to base for next row.
    # Total advance = m*8 bytes always.
    # So: subq $8, %r13; imulq %r10, %rax; subq %rax, %r13? Simpler: keep base in another reg.
    # Use r8 for s_base.
    movq %r13, %r8             # save base? No, r13 is s. We modified it.
    # Better: don't modify r13. Use rsi as running pointer.
    # Let's restart AGAIN with non-destructive pointer for s.

    # We have r13 = s (base). Use rsi as pointer into s.
    # We have r10 = m, r11 = n, r12 = A, rbp = r, r15 = p, r14 = q.
    # rbx = i.

    # --- Final clean version for s = A^T r ---
    xorq %rax, %rax
    xorpd %xmm0, %xmm0
    testq %r10, %r10
    jz 9f
init_s_loop3:
    movapd %xmm0, (%r13,%rax,8)
    addq $2, %rax
    cmpq %r10, %rax
    jne init_s_loop3

    xorq %rbx, %rbx            # i = 0
    testq %r11, %r11
    jz 9f

loop_i:
    movsd (%rbp,%rbx,8), %xmm5     # r[i]
    imulq %r10, %rbx               # rbx = i * m
    leaq (%r12,%rbx,8), %rdi       # rdi = A[i]
    movapd %xmm5, %xmm4
    unpcklpd %xmm5, %xmm4          # broadcast r[i]

    movq %r10, %rcx
    shrq $1, %rcx
    jz rem_j
    xorq %rsi, %rsi                # j = 0 (byte offset? or index)
    # Use rsi as byte offset for s and A[i]
    # rsi = 0
vec_j:
    movupd (%rdi,%rsi), %xmm1
    mulpd %xmm4, %xmm1
    addpd (%r13,%rsi), %xmm1
    movapd %xmm1, (%r13,%rsi)
    addq $16, %rsi
    decq %rcx
    jnz vec_j

rem_j:
    testb $1, %r10b
    jz next_i
    movsd (%rdi,%rsi), %xmm1
    mulsd %xmm5, %xmm1
    addsd (%r13,%rsi), %xmm1
    movsd %xmm1, (%r13,%rsi)

next_i:
    # rbx currently holds i*m. Need i for next iteration.
    # i = rbx / m. But division is slow.
    # Instead, keep i in a separate register. Use r8 for i.
    # Let's use r8 for i, rbx for i*m.
    # But we overwrote rbx with i*m. We can recover i = rbx / m? No.
    # Restart: use r8 for i, rbx for i*m.
    jmp 9f # placeholder

    # Let's do it right this time.
    # r8 = i, rbx = i*m.
    # Initialize r8=0, rbx=0.
    # Loop:
    #   load r[r8]
    #   rdi = A + rbx
    #   inner loop over j with rsi offset
    #   r8++
    #   rbx += m
    #   cmp r8, n

    # We have enough registers.
    # r10=m, r11=n, r12=A, r13=s, rbp=r.
    # Free: rax, rbx, rcx, rdx, rsi, rdi, r8, r9, r14, r15.
    # Use r8 = i, rbx = i*m.

    # --- Initialize s to 0 ---
    xorq %rax, %rax
    xorpd %xmm0, %xmm0
    testq %r10, %r10
    jz 9f
init_s:
    movapd %xmm0, (%r13,%rax,8)
    addq $2, %rax
    cmpq %r10, %rax
    jne init_s

    # --- Outer loop i ---
    xorq %r8, %r8        # i = 0
    xorq %rbx, %rbx      # i*m = 0
    testq %r11, %r11
    jz 9f

outer_i:
    movsd (%rbp,%r8,8), %xmm5      # r[i]
    leaq (%r12,%rbx,8), %rdi       # A[i]
    movapd %xmm5, %xmm4
    unpcklpd %xmm5, %xmm4          # xmm4 = {r[i], r[i]}

    movq %r10, %rcx
    shrq $1, %rcx                  # m/2
    jz inner_rem
    xorq %rsi, %rsi                # byte offset j*8

inner_vec:
    movupd (%rdi,%rsi), %xmm1
    mulpd %xmm4, %xmm1
    addpd (%r13,%rsi), %xmm1
    movapd %xmm1, (%r13,%rsi)
    addq $16, %rsi
    decq %rcx
    jnz inner_vec

inner_rem:
    testb $1, %r10b
    jz next_i2
    movsd (%rdi,%rsi), %xmm1
    mulsd %xmm5, %xmm1
    addsd (%r13,%rsi), %xmm1
    movsd %xmm1, (%r13,%rsi)

next_i2:
    incq %r8
    addq %r10, %rbx                # rbx += m
    cmpq %r11, %r8
    jne outer_i

9:  # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size bicg, .-bicg
