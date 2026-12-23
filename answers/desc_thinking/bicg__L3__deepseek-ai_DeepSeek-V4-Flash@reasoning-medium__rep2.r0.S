/* bicg.S - implementation of bicg function using AVX2 */
.text
.globl bicg
bicg:
    /* Prologue: save callee-saved registers */
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Save arguments to callee-saved/other registers */
    movq %rdi, %r12          /* m */
    movq %rsi, %r13          /* n */
    movq %rdx, %r14          /* A */
    movq %rcx, %r15          /* s */
    movq %r8, %rbx           /* q */
    movq %r9, %r10           /* p */
    movq 16(%rbp), %r11      /* r (7th arg on stack) */

    /* Zero out s[0 .. m-1] */
    vxorpd %xmm0, %xmm0, %xmm0
    xorl %ecx, %ecx
.Lzero_s_loop:
    cmpq %r12, %rcx
    jge .Lzero_s_done
    movsd %xmm0, (%r15,%rcx,8)
    incq %rcx
    jmp .Lzero_s_loop
.Lzero_s_done:

    /* rsi = m * 8 (row stride in bytes) */
    movq %r12, %rsi
    shlq $3, %rsi

    /* rdx = A (current row pointer) */
    movq %r14, %rdx

    /* rax = m - 4 (limit for vector loop) */
    movq %r12, %rax
    subq $4, %rax

    /* Outer loop over rows j = 0 .. n-1 */
    xorl %edi, %edi          /* j = 0 */
.Lrow_loop:
    cmpq %r13, %rdi
    jge .Lrow_loop_done

    /* Load r[j] and broadcast to 4 doubles */
    vmovsd (%r11,%rdi,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    /* Scalar accumulator for q[j] */
    vxorpd %xmm8, %xmm8, %xmm8

    /* Vector accumulator for row dot product */
    vxorpd %ymm2, %ymm2, %ymm2

    /* i = 0 */
    xorl %ecx, %ecx

    /* Check if we can enter the vector loop (i <= m-4) */
    cmpq %rax, %rcx
    jg .Lremainder_start

.Lvector_loop:
    /* Load 4 doubles from A and p */
    vmovupd (%rdx,%rcx,8), %ymm4   /* A[i..i+3] */
    vmovupd (%r10,%rcx,8), %ymm5   /* p[i..i+3] */

    /* s[i..i+3] += A[i..i+3] * r_j */
    vmulpd %ymm4, %ymm1, %ymm6
    vmovupd (%r15,%rcx,8), %ymm3
    vaddpd %ymm6, %ymm3, %ymm3
    vmovupd %ymm3, (%r15,%rcx,8)

    /* q_accum_vec += A[i..i+3] * p[i..i+3] */
    vmulpd %ymm4, %ymm5, %ymm6
    vaddpd %ymm2, %ymm6, %ymm2

    addq $4, %rcx
    cmpq %rax, %rcx
    jle .Lvector_loop

.Lafter_vector:
    /* Reduce 4‑lane sum in ymm2 to scalar and add to xmm8 */
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm3      /* low128 + high128 */
    vhaddpd %xmm3, %xmm3, %xmm3     /* horizontal sum */
    vaddsd %xmm3, %xmm8, %xmm8

.Lremainder_start:
    /* Scalar remainder for i = rcx .. m-1 */
    cmpq %r12, %rcx
    jge .Lrow_finish

.Lscalar_loop:
    /* Load A[i] and p[i] */
    vmovsd (%rdx,%rcx,8), %xmm4
    vmovsd (%r10,%rcx,8), %xmm5

    /* s[i] += A[i] * r_j */
    vmovsd (%r15,%rcx,8), %xmm6
    vmovapd %xmm4, %xmm7            /* copy A[i] */
    vmulsd %xmm1, %xmm7, %xmm7      /* A[i]*r_j */
    vaddsd %xmm7, %xmm6, %xmm6
    vmovsd %xmm6, (%r15,%rcx,8)

    /* q_j += A[i] * p[i] */
    vmulsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm4, %xmm8, %xmm8

    incq %rcx
    cmpq %r12, %rcx
    jl .Lscalar_loop

.Lrow_finish:
    /* Store q[j] */
    vmovsd %xmm8, (%rbx,%rdi,8)

    /* Advance row pointer to next row */
    addq %rsi, %rdx

    incq %rdi
    jmp .Lrow_loop

.Lrow_loop_done:

    /* Epilogue: restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
