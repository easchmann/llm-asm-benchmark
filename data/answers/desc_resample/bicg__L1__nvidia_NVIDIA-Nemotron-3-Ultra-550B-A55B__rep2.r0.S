.section .text
.globl bicg
.type bicg, @function
bicg:
    /* Load 7th argument (r) from stack before pushing */
    movq    8(%rsp), %r10

    /* Save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move arguments to working registers */
    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n (will be moved to RCX for outer loop)
    movq    %rdx, %r14          # A base
    movq    %rcx, %r15          # s base
    /* %r8 = q base */
    movq    %r9, %rbx           # p base
    /* %r10 = r base (already loaded) */

    /* Zero the s array (length m) */
    vxorpd  %ymm0, %ymm0, %ymm0     # zero vector
    movq    %r12, %rcx              # m
    movq    %r15, %rsi              # s base
    testq   %rcx, %rcx
    jz      .zero_done
.zero_vec_loop:
    cmpq    $4, %rcx
    jl      .zero_scalar
    vmovupd %ymm0, (%rsi)
    addq    $32, %rsi
    subq    $4, %rcx
    jmp     .zero_vec_loop
.zero_scalar:
    testq   %rcx, %rcx
    jz      .zero_done
    movq    $0, (%rsi)              # store scalar zero (double)
    addq    $8, %rsi
    decq    %rcx
    jmp     .zero_scalar
.zero_done:

    /* Prepare outer loop */
    movq    %r13, %rcx              # outer loop counter = n

    /* Compute constants */
    leaq    (,%r12,8), %r9          # row_stride = m * 8
    movq    %r12, %r11
    shrq    $2, %r11                # vec_count = m / 4
    movq    %r12, %r13
    andq    $3, %r13                # rem_count = m % 4 (now in R13)

    /* Initialize row pointers */
    movq    %r14, %rax              # A_row = A base
    /* %r8 = q_ptr (q base) */
    /* %r10 = r_ptr (r base) */
    /* %rbx = p base */
    /* %r15 = s base */

.outer_loop:
    /* Load r[i] and broadcast */
    vmovsd  (%r10), %xmm1
    vbroadcastsd %xmm1, %ymm2
    addq    $8, %r10                # advance r_ptr for next row

    /* Initialize accumulators */
    vxorpd  %ymm1, %ymm1, %ymm1     # vector dot product accumulator
    vxorpd  %xmm0, %xmm0, %xmm0     # scalar dot product accumulator (remainder)

    /* Set up inner loop pointers */
    movq    %rax, %rdi              # A_ptr
    movq    %rbx, %rsi              # p_ptr
    movq    %r15, %rdx              # s_ptr

    /* Vectorized inner loop (4 doubles per iteration) */
    movq    %r11, %rbp              # vec_counter = vec_count
    testq   %rbp, %rbp
    jz      .inner_vec_done

.inner_vec_loop:
    vmovupd (%rdi), %ymm3           # load A[i][j..j+3]
    vmovupd (%rsi), %ymm4           # load p[j..j+3]
    vmulpd  %ymm3, %ymm4, %ymm5     # A * p
    vaddpd  %ymm5, %ymm1, %ymm1     # accumulate dot product

    vmovupd (%rdx), %ymm6           # load s[j..j+3]
    vmulpd  %ymm3, %ymm2, %ymm7     # r_i * A
    vaddpd  %ymm7, %ymm6, %ymm6     # s += r_i * A
    vmovupd %ymm6, (%rdx)           # store s

    addq    $32, %rdi
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rbp
    jnz     .inner_vec_loop

.inner_vec_done:
    /* Scalar remainder loop */
    movq    %r13, %rbp              # rem_counter = rem_count
    testq   %rbp, %rbp
    jz      .inner_done

.inner_scalar_loop:
    vmovsd  (%rdi), %xmm3           # load A[i][j]
    vmovsd  (%rsi), %xmm4           # load p[j]
    vmulsd  %xmm3, %xmm4, %xmm5     # A * p
    vaddsd  %xmm5, %xmm0, %xmm0     # accumulate scalar dot product

    vmovsd  (%rdx), %xmm6           # load s[j]
    vmulsd  %xmm3, %xmm2, %xmm7     # r_i * A
    vaddsd  %xmm7, %xmm6, %xmm6     # s += r_i * A
    vmovsd  %xmm6, (%rdx)           # store s

    addq    $8, %rdi
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rbp
    jnz     .inner_scalar_loop

.inner_done:
    /* Horizontal sum of vector dot product */
    vextractf128 $1, %ymm1, %xmm3   # high 128 bits
    vaddpd  %xmm1, %xmm3, %xmm3     # add low 128 bits
    vhaddpd %xmm3, %xmm3, %xmm3     # horizontal add -> sum in low 64 bits
    vaddsd  %xmm0, %xmm3, %xmm3     # add scalar remainder
    vmovsd  %xmm3, (%r8)            # store q[i]

    /* Advance to next row */
    addq    %r9, %rax               # A_row += stride
    addq    $8, %r8                 # q_ptr++

    decq    %rcx
    jnz     .outer_loop

    /* Restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
