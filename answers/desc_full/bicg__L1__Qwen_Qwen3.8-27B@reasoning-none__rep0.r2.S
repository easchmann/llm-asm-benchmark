.text
.globl bicg
.type bicg, @function

bicg:
    # System V AMD64 ABI arguments:
    # rdi = m
    # rsi = n
    # rdx = A (const double *)
    # rcx = s (double *)
    # r8  = q (double *)
    # r9  = p (const double *)
    # [rsp+8] = r (const double *)

    # Save callee-saved registers and set up frame
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    movq %rsp, %rbp

    # Save arguments to callee-saved / scratch registers
    # r12 = m
    # r13 = n
    # r14 = A
    # r15 = s
    # rbx = q
    # r10 = p
    # r11 = r (load from stack)
    
    movq %rdi, %r12
    movq %rsi, %r13
    movq %rdx, %r14
    movq %rcx, %r15
    movq %r8, %rbx
    movq %r9, %r10
    # Load r from stack: after 6 pushes (6*8=48 bytes), original rsp is at rsp+48
    # The r pointer was at original [rsp+8], which is now at [rsp+48+8] = [rsp+56]
    movq 56(%rsp), %r11   # r11 = r pointer

    # --- Zero out s[0..m-1] ---
    # s is at r15, m doubles
    # We'll zero in chunks of 4 doubles (32 bytes) using movdqa, with scalar remainder.
    movq %r12, %rcx       # rcx = m (count)
    movq %r15, %rax       # rax = s pointer
    xorpd %xmm0, %xmm0    # xmm0 = 0

    # Number of 4-double blocks
    movq %rcx, %rdx
    shrq $2, %rdx         # rdx = m / 4
    testq %rdx, %rdx
    jz 1f

    # Zero the full blocks
    movq %rax, %rsi
2:
    movdqa %xmm0, (%rsi)
    movdqa %xmm0, 16(%rsi)
    addq $32, %rsi
    decq %rdx
    jnz 2b

    # Compute start of remainder: s + (m/4)*32
    movq %r15, %rsi
    movq %r12, %rdx
    shrq $2, %rdx
    imulq $32, %rdx
    addq %rdx, %rsi
    # Compute remainder count
    movq %r12, %rcx
    andq $3, %rcx         # rcx = m % 4

    jmp 3f

1:
    # m < 4, so no full blocks, remainder starts at s
    movq %r15, %rsi
    movq %r12, %rcx       # rcx = m % 4 (but m < 4, so rcx = m)

3:
    # Zero the remaining rcx doubles (0 to 3)
    testq %rcx, %rcx
    jle 4f
5:
    movq %xmm0, (%rsi)
    addq $8, %rsi
    decq %rcx
    jnz 5b
4:

    # --- Main loop over rows i = 0 to n-1 ---
    movq $0, %rax         # rax = i (row index)
    cmpq %rax, %r13
    jge 100f

    # Outer loop: for each row i
6:
    # i is in rax
    # Load r[i]
    leaq (%r11, %rax, 8), %rdx
    movsd (%rdx), %xmm1   # xmm1 = r[i]

    # Compute pointer to A[i][0] = A + i*m*8
    movq %rax, %rcx
    imulq %r12, %rcx      # rcx = i * m
    imulq $8, %rcx        # rcx = i * m * 8
    addq %r14, %rcx
    movq %rcx, %rsi       # rsi = &A[i][0]

    # Set up pointers for p and s
    movq %r10, %rdx       # rdx = p
    movq %r15, %r9        # r9 = s

    # Dot product accumulator
    xorpd %xmm2, %xmm2    # xmm2 = 0 (dot product)

    # Process m elements in chunks of 4
    movq %r12, %rcx       # rcx = m (count)
    movq %rcx, %rdx
    shrq $2, %rdx         # rdx = m / 4
    testq %rdx, %rdx
    jz 7f

    # Inner loop: 4 doubles at a time
    # We need to be careful with register usage. Let's use:
    # xmm3, xmm4 for A values
    # xmm5, xmm6 for p values
    # xmm7 for temp
8:
    # Load 4 doubles from A row (2 xmm registers)
    movapd (%rsi), %xmm3
    movapd 16(%rsi), %xmm4

    # Load 4 doubles from p
    movapd (%rdx), %xmm5
    movapd 16(%rdx), %xmm6

    # Multiply A * p for dot product
    movapd %xmm3, %xmm7
    mulpd %xmm5, %xmm7    # xmm7 = A[0..1] * p[0..1]
    addpd %xmm7, %xmm2    # dot += A[0]*p[0] + A[1]*p[1]

    movapd %xmm4, %xmm7
    mulpd %xmm6, %xmm7    # xmm7 = A[2..3] * p[2..3]
    addpd %xmm7, %xmm2    # dot += A[2]*p[2] + A[3]*p[3]

    # Now compute r[i] * A[0..3] and add to s[0..3]
    # xmm3 = A[0], A[1]
    # xmm4 = A[2], A[3]
    mulpd %xmm1, %xmm3    # xmm3 = r[i] * A[0..1]
    mulpd %xmm1, %xmm4    # xmm4 = r[i] * A[2..3]

    # Load s[0..1], s[2..3]
    movapd (%r9), %xmm7
    movapd 16(%r9), %xmm6

    addpd %xmm3, %xmm7    # s[0..1] += r[i]*A[0..1]
    addpd %xmm4, %xmm6    # s[2..3] += r[i]*A[2..3]

    # Store back
    movapd %xmm7, (%r9)
    movapd %xmm6, 16(%r9)

    # Advance pointers
    addq $32, %rsi        # A row pointer
    addq $32, %rdx        # p pointer
    addq $32, %r9         # s pointer

    decq %rdx
    jnz 8b

    # Handle remainder: m % 4 elements
    movq %r12, %rcx
    andq $3, %rcx         # rcx = m % 4

7:
    # Remainder loop: process one element at a time
    # If we jumped from 7f, rsi, rdx, r9 point to the start of the row
    # If we came from the full block loop, they point to the start of the remainder
    testq %rcx, %rcx
    jle 9f
11:
    # Process one element
    movsd (%rsi), %xmm3   # xmm3 = A[j]
    movsd (%rdx), %xmm4   # xmm4 = p[j]

    # Dot product
    mulsd %xmm3, %xmm4    # xmm4 = A[j] * p[j]
    addsd %xmm4, %xmm2    # dot += A[j]*p[j]

    # s update: s[j] += r[i] * A[j]
    movsd (%r9), %xmm5    # xmm5 = s[j]
    mulsd %xmm1, %xmm3    # xmm3 = r[i] * A[j]
    addsd %xmm3, %xmm5    # s[j] += r[i]*A[j]
    movsd %xmm5, (%r9)    # store s[j]

    addq $8, %rsi
    addq $8, %rdx
    addq $8, %r9

    decq %rcx
    jnz 11b

9:
    # Horizontal sum of dot product accumulator
    # xmm2 = [dot_lo, dot_hi]
    # We need dot_lo + dot_hi
    movapd %xmm2, %xmm3
    shufpd $1, %xmm2, %xmm3   # xmm3 = [dot_hi, dot_lo]
    addpd %xmm2, %xmm3        # xmm3 = [dot_lo+dot_hi, dot_hi+dot_lo]
    # Both lanes are now equal to the sum. Extract one.
    # Use movsd to extract the low element
    # Actually, let's just use the low element directly
    # Store q[i]
    leaq (%rbx, %rax, 8), %rdx
    movsd %xmm3, (%rdx)

    # Next row
    incq %rax
    cmpq %rax, %r13
    jl 6b

100:
    # Epilogue
    movq %rbp, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size bicg, .-bicg
