#include <immintrin.h>

.globl bicg
.type bicg, @function
bicg:
    # rdi = m (columns)
    # rsi = n (rows)
    # rdx = A (matrix n x m)
    # rcx = s (output vector m)
    # r8  = q (output vector n)
    # r9  = p (input vector m)
    # [rsp+8] = r (input vector n)  (7th argument on stack)

    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Copy arguments to callee-saved registers
    movq    %rdi, %r12        # r12 = m
    movq    %rsi, %r13        # r13 = n
    movq    %rdx, %r14        # r14 = A
    movq    %rcx, %r15        # r15 = s
    movq    %r8,  %rbp        # rbp = q
    movq    %r9,  %rbx        # rbx = p
    movq    56(%rsp), %rsi    # rsi = r (7th arg: entry_rsp+8 = rsp+48+8 = rsp+56)

    # ---------------------------------------------------------
    # Compute q = A * p  (q size n, A n x m, p size m)
    # ---------------------------------------------------------
    # rbp = q, r14 = A, rbx = p, r12 = m, r13 = n
    testq   %r13, %r13
    jle     .L_q_done

    xorq    %r10, %r10        # r10 = row index i = 0
.L_q_outer_loop:
    # Initialize 4 YMM accumulators to zero
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    # Pointers for this row
    movq    %r12, %rcx        # rcx = remaining columns (m)
    imulq   %r12, %r10        # r10 = i * m (element index)
    leaq    (%r14,%r10,8), %rdx   # rdx = &A[i][0]
    movq    %rbx, %r8         # r8 = p base
    xorq    %r10, %r10        # Clear r10 for next iteration (will be incremented at end)
    # Actually, better to keep i in a separate reg. Use r11 for i.
    # Let's fix register usage: r11 = i.
    # We used r10 for i*m. Let's use r11 for i.
    # Revert: use r11 for loop counter i.
    # Current state: r10 holds i*m. We need i for store and loop.
    # Let's restart register assignment for clarity in the loop.

    # Registers:
    # r12 = m, r13 = n
    # r14 = A, r15 = s, rbp = q, rbx = p, rsi = r
    # r11 = i (row index)
    # r10 = tmp (i*m)
    # rcx = remaining m
    # rdx = A ptr, r8 = p ptr
    # ymm0-3 = acc

    # We are inside loop with i in r11? No, we used r10 for i.
    # Let's rewrite the loop structure cleanly.

    jmp .L_q_loop_init

.L_q_loop_init:
    # r11 = i
    xorq    %r11, %r11
    jmp     .L_q_loop_test

.L_q_loop_body:
    # i in r11
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    movq    %r12, %rcx        # rcx = m
    imulq   %r12, %r11        # r10 = i * m (reuse r10)
    leaq    (%r14,%r10,8), %rdx   # rdx = &A[i][0]
    movq    %rbx, %r8         # r8 = p

.L_q_vec_loop:
    cmpq    $16, %rcx
    jl      .L_q_scalar_loop

    # Load 4 p elements (4 YMM = 16 doubles)
    vmovupd (%r8), %ymm4
    vmovupd 32(%r8), %ymm5
    vmovupd 64(%r8), %ymm6
    vmovupd 96(%r8), %ymm7

    # Load 4 A elements
    vmovupd (%rdx), %ymm8
    vmovupd 32(%rdx), %ymm9
    vmovupd 64(%rdx), %ymm10
    vmovupd 96(%rdx), %ymm11

    # FMADD: sum = sum + A * p
    vfmadd231pd %ymm4, %ymm8, %ymm0
    vfmadd231pd %ymm5, %ymm9, %ymm1
    vfmadd231pd %ymm6, %ymm10, %ymm2
    vfmadd231pd %ymm7, %ymm11, %ymm3

    addq    $128, %rdx        # A += 16 doubles
    addq    $128, %r8         # p += 16 doubles
    subq    $16, %rcx
    jmp     .L_q_vec_loop

.L_q_scalar_loop:
    testq   %rcx, %rcx
    jz      .L_q_hsum

    cmpq    $4, %rcx
    jl      .L_q_scalar_1

    # Process 4 doubles (1 YMM)
    vmovupd (%r8), %ymm4
    vmovupd (%rdx), %ymm8
    vfmadd231pd %ymm4, %ymm8, %ymm0
    addq    $32, %rdx
    addq    $32, %r8
    subq    $4, %rcx
    jmp     .L_q_scalar_loop

.L_q_scalar_1:
    # Process 1 double
    vmovsd  (%r8), %xmm4
    vmulsd  (%rdx), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    addq    $8, %rdx
    addq    $8, %r8
    decq    %rcx
    jnz     .L_q_scalar_1

.L_q_hsum:
    # Horizontal sum of ymm0, ymm1, ymm2, ymm3 -> xmm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    # Sum ymm0 lanes
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0  # vhaddpd only adds pairs, need twice for 4 elements? 
    # Actually vhaddpd: xmm0 = [a0+a1, a2+a3, ...]. 
    # After vaddpd xmm1,xmm0: xmm0 has 4 elements (sums of 4 lanes each).
    # vhaddpd %xmm0, %xmm0, %xmm0 -> [a0+a1, a2+a3]. 
    # vhaddpd again -> [(a0+a1)+(a2+a3)].
    vmovsd  %xmm0, (%rbp,%r11,8)  # q[i] = sum

    # Restore i*m for next iteration? No, r11 is i.
    # Increment i
    incq    %r11

.L_q_loop_test:
    cmpq    %r13, %r11
    jl      .L_q_loop_body

.L_q_done:
    # ---------------------------------------------------------
    # Compute s = A^T * r  (s size m, A n x m, r size n)
    # ---------------------------------------------------------
    # r15 = s, r14 = A, rsi = r, r12 = m, r13 = n
    testq   %r12, %r12
    jle     .L_s_done

    # Initialize s to zero
    movq    %r12, %rcx        # rcx = m
    xorq    %rax, %rax
    vxorpd  %ymm0, %ymm0, %ymm0
.L_s_zero_loop:
    cmpq    $4, %rcx
    jl      .L_s_zero_scalar
    vmovupd %ymm0, (%r15,%rax,8)
    addq    $4, %rax
    subq    $4, %rcx
    jmp     .L_s_zero_loop
.L_s_zero_scalar:
    testq   %rcx, %rcx
    jz      .L_s_zero_done
    vmovsd  %xmm0, (%r15,%rax,8)
    incq    %rax
    decq    %rcx
    jmp     .L_s_zero_scalar
.L_s_zero_done:

    # Loop over rows i (0 to n-1)
    xorq    %r11, %r11        # r11 = i
.L_s_outer_loop:
    # Load r[i] broadcast to YMM
    vbroadcastsd (%rsi,%r11,8), %ymm4

    # Pointers
    imulq   %r12, %r11        # r10 = i * m
    leaq    (%r14,%r10,8), %rdx   # rdx = &A[i][0]
    movq    %r15, %r8         # r8 = s base
    movq    %r12, %rcx        # rcx = m

.L_s_vec_loop:
    cmpq    $4, %rcx
    jl      .L_s_scalar_loop

    # Load 4 elements of A row
    vmovupd (%rdx), %ymm0
    # Load 4 elements of s
    vmovupd (%r8), %ymm1
    # FMADD: s = s + A * r_i
    vfmadd231pd %ymm4, %ymm0, %ymm1
    # Store back to s
    vmovupd %ymm1, (%r8)

    addq    $32, %rdx
    addq    $32, %r8
    subq    $4, %rcx
    jmp     .L_s_vec_loop

.L_s_scalar_loop:
    testq   %rcx, %rcx
    jz      .L_s_next_row

    # Process 1 double
    vmovsd  (%rdx), %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vaddsd  (%r8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r8)

    addq    $8, %rdx
    addq    $8, %r8
    decq    %rcx
    jmp     .L_s_scalar_loop

.L_s_next_row:
    # Restore i (r11 was overwritten by imul)
    # We lost i. Need separate register for i.
    # r11 used for i, but imul r12, r11 -> r11 = i*m.
    # Use r10 for i, r11 for i*m? Or keep i in r9?
    # r9 is free (was p, but p not used here).
    # Let's use r9 for i.
    jmp .L_s_redo

.L_s_redo:
    # Rewrite s computation with correct registers.
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# The above has register allocation issues in the s-loop.
# Let's write the complete correct version now.

.section .text
.globl bicg
.type bicg, @function
bicg:
    # Arguments:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12        # r12 = m
    movq    %rsi, %r13        # r13 = n
    movq    %rdx, %r14        # r14 = A
    movq    %rcx, %r15        # r15 = s
    movq    %r8,  %rbp        # rbp = q
    movq    %r9,  %rbx        # rbx = p
    movq    56(%rsp), %rsi    # rsi = r

    # ---------------------------------------------------------
    # q = A * p
    # ---------------------------------------------------------
    testq   %r13, %r13
    jle     .L_q_done_final

    xorq    %r11, %r11        # r11 = i (row index)
.L_q_loop:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    movq    %r12, %rcx        # rcx = m
    movq    %r11, %r10
    imulq   %r12, %r10        # r10 = i * m
    leaq    (%r14,%r10,8), %rdx   # rdx = &A[i][0]
    movq    %rbx, %r8         # r8 = p

.L_q_vec:
    cmpq    $16, %rcx
    jl      .L_q_scalar

    vmovupd (%r8), %ymm4
    vmovupd 32(%r8), %ymm5
    vmovupd 64(%r8), %ymm6
    vmovupd 96(%r8), %ymm7

    vmovupd (%rdx), %ymm8
    vmovupd 32(%rdx), %ymm9
    vmovupd 64(%rdx), %ymm10
    vmovupd 96(%rdx), %ymm11

    vfmadd231pd %ymm4, %ymm8, %ymm0
    vfmadd231pd %ymm5, %ymm9, %ymm1
    vfmadd231pd %ymm6, %ymm10, %ymm2
    vfmadd231pd %ymm7, %ymm11, %ymm3

    addq    $128, %rdx
    addq    $128, %r8
    subq    $16, %rcx
    jmp     .L_q_vec

.L_q_scalar:
    testq   %rcx, %rcx
    jz      .L_q_hsum_final

    cmpq    $4, %rcx
    jl      .L_q_scalar1

    vmovupd (%r8), %ymm4
    vmovupd (%rdx), %ymm8
    vfmadd231pd %ymm4, %ymm8, %ymm0
    addq    $32, %rdx
    addq    $32, %r8
    subq    $4, %rcx
    jmp     .L_q_scalar

.L_q_scalar1:
    vmovsd  (%r8), %xmm4
    vmulsd  (%rdx), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    addq    $8, %rdx
    addq    $8, %r8
    decq    %rcx
    jnz     .L_q_scalar1

.L_q_hsum_final:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbp,%r11,8)

    incq    %r11
    cmpq    %r13, %r11
    jl      .L_q_loop

.L_q_done_final:
    # ---------------------------------------------------------
    # s = A^T * r
    # ---------------------------------------------------------
    testq   %r12, %r12
    jle     .L_s_done_final

    # Zero s
    movq    %r12, %rcx
    xorq    %rax, %rax
    vxorpd  %ymm0, %ymm0, %ymm0
.L_s_zero:
    cmpq    $4, %rcx
    jl      .L_s_zero1
    vmovupd %ymm0, (%r15,%rax,8)
    addq    $4, %rax
    subq    $4, %rcx
    jmp     .L_s_zero
.L_s_zero1:
    testq   %rcx, %rcx
    jz      .L_s_rows
    vmovsd  %xmm0, (%r15,%rax,8)
    incq    %rax
    decq    %rcx
    jmp     .L_s_zero1

.L_s_rows:
    xorq    %r11, %r11        # r11 = i
.L_s_outer:
    vbroadcastsd (%rsi,%r11,8), %ymm4  # ymm4 = r[i]

    movq    %r11, %r10
    imulq   %r12, %r10        # r10 = i * m
    leaq    (%r14,%r10,8), %rdx   # rdx = &A[i][0]
    movq    %r15, %r8         # r8 = s
    movq    %r12, %rcx        # rcx = m

.L_s_vec:
    cmpq    $4, %rcx
    jl      .L_s_scalar

    vmovupd (%rdx), %ymm0
    vmovupd (%r8), %ymm1
    vfmadd231pd %ymm4, %ymm0, %ymm1
    vmovupd %ymm1, (%r8)

    addq    $32, %rdx
    addq    $32, %r8
    subq    $4, %rcx
    jmp     .L_s_vec

.L_s_scalar:
    testq   %rcx, %rcx
    jz      .L_s_next

    vmovsd  (%rdx), %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vaddsd  (%r8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r8)

    addq    $8, %rdx
    addq    $8, %r8
    decq    %rcx
    jmp     .L_s_scalar

.L_s_next:
    incq    %r11
    cmpq    %r13, %r11
    jl      .L_s_outer

.L_s_done_final:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size bicg, .-bicg
