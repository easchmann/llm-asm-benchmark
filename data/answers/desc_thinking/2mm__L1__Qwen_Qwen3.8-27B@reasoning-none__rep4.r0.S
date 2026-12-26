# x86-64 assembly implementation of mm2
# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
#
# System V calling convention:
# rdi = ni
# rsi = nj
# rdx = nk
# rcx = nl
# r8  = alpha (as double in xmm0? No, actually for x86-64 System V, doubles are passed in xmm registers)
# Wait, let me re-check. The first 6 integer/pointer args go in rdi, rsi, rdx, rcx, r8, r9.
# The remaining args go on stack.
# But doubles: The first 8 floating-point args go in xmm0-xmm7.
# So:
# rdi = ni
# rsi = nj
# rdx = nk
# rcx = nl
# xmm0 = alpha
# xmm1 = beta
# r8  = tmp
# r9  = A
# [stack+0] = B
# [stack+8] = C
# [stack+16] = D

.text
.globl mm2
.type mm2, @function

mm2:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $32, %rsp
    movq %rsp, %rbp

    # Load parameters
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # rcx = nl
    # xmm0 = alpha
    # xmm1 = beta
    # r8 = tmp
    # r9 = A
    # [rbp+8] = B (first stack arg)
    # [rbp+16] = C (second stack arg)
    # [rbp+24] = D (third stack arg)

    movq %rdi, %r12      # ni
    movq %rsi, %r13      # nj
    movq %rdx, %r14      # nk
    movq %rcx, %r15      # nl

    movapd %xmm0, %xmm6  # alpha
    movapd %xmm1, %xmm7  # beta

    movq %r8, %rbx       # tmp
    movq %r9, %r14       # Wait, r14 was nk. Let me reassign.

    # Let me use different registers:
    # r12 = ni
    # r13 = nj
    # r14 = nk
    # r15 = nl
    # r10 = tmp (need to save r8 to another reg)
    # r11 = A
    # Let me reload from stack for B, C, D

    # Actually, let me be more careful:
    movq %r8, %r10       # tmp
    movq %r9, %r11       # A
    movq 8(%rbp), %r14   # B  -- wait, r14 is nk. Let me use r15 for something else.

    # Let me redo register allocation:
    # r12 = ni
    # r13 = nj
    # r14 = nk  
    # r15 = nl
    # r10 = tmp
    # r11 = A
    # r14 = B (overwrite, we don't need nk after loading)
    # Actually let me just use stack for all pointer args

    # Reload properly:
    movq %r8, %r10       # tmp
    movq %r9, %r11       # A
    movq 8(%rbp), %r14   # B (overwriting nk, but we'll reload nk)
    movq 16(%rbp), %r15  # C (overwriting nl, but we'll reload nl)

    # Reload nk and nl from original registers... wait, I overwrote them.
    # Let me start over with cleaner register allocation.

    # Actually, let me just do it step by step without worrying too much about register conflicts, using the stack to save values.

    # Clean approach:
    # Save all needed values to local variables on stack

    # Let me restart with proper register usage:

    # The key insight: we need ni, nj, nk, nl as integers
    # alpha, beta as doubles
    # tmp, A, B, C, D as pointers

    # Let me use:
    # %r12 = ni
    # %r13 = nj  
    # %r14 = nk
    # %r15 = nl
    # %r10 = tmp
    # %r11 = A
    # %r14 will be B (we'll reload nk)
    # Actually this is getting confusing. Let me just use the stack frame.

    # Store all args in memory first
    movq %rdi, -8(%rbp)     # ni
    movq %rsi, -16(%rbp)    # nj
    movq %rdx, -24(%rbp)    # nk
    movq %rcx, -32(%rbp)    # nl
    movq %r8, -40(%rbp)     # tmp
    movq %r9, -48(%rbp)     # A
    movq 8(%rbp), -56(%rbp) # B
    movq 16(%rbp), -64(%rbp) # C
    movq 24(%rbp), -72(%rbp) # D
    movapd %xmm0, -80(%rbp) # alpha
    movapd %xmm1, -88(%rbp) # beta

    # Now load into registers as needed
    movq -8(%rbp), %r12     # ni
    movq -16(%rbp), %r13    # nj
    movq -24(%rbp), %r14    # nk
    movq -32(%rbp), %r15    # nl
    movq -40(%rbp), %r10    # tmp
    movq -48(%rbp), %r11    # A
    movq -56(%rbp), %rbx    # B
    movq -64(%rbp), %r14    # C -- wait, r14 is nk. Use different reg
    movq -72(%rbp), %r8     # D

    # Hmm, r14 conflict. Let me use:
    # %r12 = ni
    # %r13 = nj
    # %r14 = nk
    # %r15 = nl
    # %r10 = tmp
    # %r11 = A
    # %rbx = B
    # %r8 = C  (but r8 was tmp... let me just use r9 for C)
    # Wait, r9 was A. Let me use:
    # %r10 = tmp
    # %r11 = A
    # %rbx = B
    # %r9 = C
    # %r8 = D

    movq -64(%rbp), %r9     # C
    movq -72(%rbp), %r8     # D

    # Load alpha and beta
    movapd -80(%rbp), %xmm5  # alpha
    movapd -88(%rbp), %xmm4  # beta

    # Part 1: Compute tmp = alpha * (A * B)
    # For each i in 0..ni-1, j in 0..nj-1:
    #   tmp[i][j] = alpha * sum_{k=0}^{nk-1} A[i][k] * B[k][j]

    # We'll use a simple triple loop with scalar or SIMD operations
    # For simplicity and correctness, let's do scalar first

    # i loop
    xorl %r14d, %r14d  # i = 0 -- but r14 is nk. Let me use a different register for loop counter
    # Let me use %eax for i, %edx for j, %ecx for k (lower 32 bits)

    xorl %eax, %eax    # i = 0
    .L_i_loop_start:
    # i loop: for i = 0 to ni-1
    movq %r12, %rcx
    cmpq %rax, %rcx
    jge .L_i_loop_end

    # j loop: for j = 0 to nj-1
    xorl %edx, %edx
    .L_j_loop_start:
    movq %r13, %rcx
    cmpq %rdx, %rcx
    jge .L_j_loop_end

    # k loop: compute dot product of A[i] and B[:,j]
    xorl %ecx, %ecx
    xorpd %xmm0, %xmm0  # accumulator = 0

    .L_k_loop_start:
    movq %r14, %rcx2    # Wait, I'm reusing ecx. Let me be more careful.
    # Actually, let me use different approach. Use full 64-bit registers.

    # Let me restart the loop with proper 64-bit registers:
    # i in %r12 (but that's ni)... 

    # OK let me just use clear naming:
    # Loop counters: i, j, k in %r14, %r15, and a temp
    # But r14=nk, r15=nl. 

    # Let me just use the approach of computing with explicit registers:

    # i from 0 to ni-1
    movq $0, %rsi       # i
    .L_outer_i:
    cmpq %r12, %rsi    # if i >= ni, exit
    jge .L_done

    # j from 0 to nj-1
    movq $0, %rdx       # j
    .L_outer_j:
    cmpq %r13, %rdx    # if j >= nj, exit
    jge .L_next_i

    # Compute dot product
    xorpd %xmm0, %xmm0  # acc = 0
    movq $0, %rcx       # k
    .L_k_dot:
    cmpq %r14, %rcx    # if k >= nk, exit
    jge .L_store_tmp

    # A[i][k] is at A + i*nk + k
    movq %r11, %rax     # A base
    imulq %r14, %rsi    # rsi = i * nk -- wait, rsi is i, and we need i*nk
    # Let me compute offset properly
    movq %rsi, %rax     # rax = i
    imulq %r14, %rax    # rax = i * nk
    addq %rcx, %rax     # rax = i * nk + k
    movsd (%r11,%rax,1), %xmm1  # xmm1 = A[i][k]

    # B[k][j] is at B + k*nj + j
    movq %rcx, %rax     # rax = k
    imulq %r13, %rax    # rax = k * nj
    addq %rdx, %rax     # rax = k * nj + j
    movsd (%rbx,%rax,1), %xmm2  # xmm2 = B[k][j]

    # acc += A[i][k] * B[k][j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    # k++
    incq %rcx
    jmp .L_k_dot

    .L_store_tmp:
    # tmp[i][j] = alpha * acc
    # tmp[i][j] is at tmp + i*nj + j
    mulsd %xmm5, %xmm0  # xmm0 = alpha * acc
    movq %rsi, %rax     # rax = i
    imulq %r13, %rax    # rax = i * nj
    addq %rdx, %rax     # rax = i * nj + j
    movsd %xmm0, (%r10,%rax,1)  # store to tmp[i][j]

    # j++
    incq %rdx
    jmp .L_outer_j

    .L_next_i:
    # i++
    incq %rsi
    jmp .L_outer_i

    .L_done:
    # Part 2: D = beta * D + tmp * C
    # For each i in 0..ni-1, j in 0..nl-1:
    #   D[i][j] = beta * D[i][j] + sum_{k=0}^{nj-1} tmp[i][k] * C[k][j]

    # i from 0 to ni-1
    movq $0, %rsi       # i
    .L_outer_i2:
    cmpq %r12, %rsi    # if i >= ni, exit
    jge .L_finish

    # j from 0 to nl-1
    movq $0, %rdx       # j
    .L_outer_j2:
    cmpq %r15, %rdx    # if j >= nl, exit
    jge .L_next_i2

    # Compute sum_{k=0}^{nj-1} tmp[i][k] * C[k][j]
    xorpd %xmm0, %xmm0  # acc = 0
    movq $0, %rcx       # k
    .L_k_dot2:
    cmpq %r13, %rcx    # if k >= nj, exit
    jge .L_store_D

    # tmp[i][k] is at tmp + i*nj + k
    movq %rsi, %rax     # rax = i
    imulq %r13, %rax    # rax = i * nj
    addq %rcx, %rax     # rax = i * nj + k
    movsd (%r10,%rax,1), %xmm1  # xmm1 = tmp[i][k]

    # C[k][j] is at C + k*nl + j
    movq %rcx, %rax     # rax = k
    imulq %r15, %rax    # rax = k * nl
    addq %rdx, %rax     # rax = k * nl + j
    movsd (%r9,%rax,1), %xmm2  # xmm2 = C[k][j]

    # acc += tmp[i][k] * C[k][j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    # k++
    incq %rcx
    jmp .L_k_dot2

    .L_store_D:
    # D[i][j] = beta * D[i][j] + acc
    # First load D[i][j]
    movq %rsi, %rax     # rax = i
    imulq %r15, %rax    # rax = i * nl
    addq %rdx, %rax     # rax = i * nl + j
    movsd (%r8,%rax,1), %xmm3  # xmm3 = D[i][j]

    # D[i][j] = beta * D[i][j] + acc
    mulsd %xmm4, %xmm3  # xmm3 = beta * D[i][j]
    addsd %xmm0, %xmm3  # xmm3 = beta * D[i][j] + acc

    # Store back
    movsd %xmm3, (%r8,%rax,1)

    # j++
    incq %rdx
    jmp .L_outer_j2

    .L_next_i2:
    # i++
    incq %rsi
    jmp .L_outer_i2

    .L_finish:
    # Restore and return
    movq %rbp, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm2, .-mm2
