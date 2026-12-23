/* 3D heat equation stencil with AVX2 vectorization */
.section .rodata
.align 32
c0_125: .double 0.125
c2:     .double 2.0

.text
.globl heat3d
.type heat3d, @function

/* Macro for one update pass: dst <- stencil(src) */
.macro UPDATE_KERNEL src_reg dst_reg
    /* Save pass counter (in %r9) */
    pushq %r9

    /* r9 = n-2, r11 = n-5 */
    movq %r13, %r9
    subq $2, %r9
    movq %r13, %r11
    subq $5, %r11

    /* Initialize row pointers for i=1, j=1 */
    leaq (\src_reg, %r10, 8), %r8          /* src_curr_row = src + (n+1)*n*8 */
    addq %r13, %r8                         /* actually leaq (\src_reg, %r10, 8) gives src + r10*8; we need + r13*8 too */
    /* Correct: leaq (\src_reg, %r10, 8) is src + r10*8. We need src + r10*8 + r13*8. */
    /* Let's do it with two lea or one lea with three components? We'll use two instructions for clarity. */
    /* Actually we can do: leaq (\src_reg, %r10, 8), %r8; leaq (%r8, %r13, 8), %r8 */
    /* But to avoid extra instructions, we'll compute directly in the macro body using lea with base+index*scale+disp? */
    /* GNU as allows leaq disp(base, index, scale). We'll use that. */
    /* Rewriting the initializations with proper addressing: */

    /* r8 = src_curr_row = src + (n*n + n)*8 = src + r10*8 + r13*8 */
    leaq (\src_reg, %r10, 8), %r8
    leaq (%r8, %r13, 8), %r8

    /* rdi = src_ip1_row = src + (2*n*n + n)*8 = src + r10*16 + r13*8 */
    leaq (\src_reg, %r10, 16), %rdi
    leaq (%rdi, %r13, 8), %rdi

    /* rsi = src_im1_row = src + n*8 */
    leaq (\src_reg, %r13, 8), %rsi

    /* rdx = src_jp1_row = src + (n*n + 2*n)*8 = src + r10*8 + r13*16 */
    leaq (\src_reg, %r10, 8), %rdx
    leaq (%rdx, %r13, 16), %rdx

    /* rcx = src_jm1_row = src + n*n*8 = src + r10*8 */
    leaq (\src_reg, %r10, 8), %rcx

    /* rax = dst_row = dst + (n*n + n)*8 */
    leaq (\dst_reg, %r10, 8), %rax
    leaq (%rax, %r13, 8), %rax

    /* i loop */
    movq $1, %rbx
.Li_loop_\@:
    /* j loop */
    movq $1, %rbp
.Lj_loop_\@:
    /* Save j counter */
    pushq %rbp
    movq $1, %rbp

    /* Vectorized k loop (step 4) */
.Lk_vec_loop_\@:
    vmovupd (%r8, %rbp, 8), %ymm0          /* center */
    vmovupd 8(%r8, %rbp, 8), %ymm1         /* k+1 */
    vmovupd -8(%r8, %rbp, 8), %ymm2        /* k-1 */
    vmovupd (%rdi, %rbp, 8), %ymm3         /* i+1 */
    vmovupd (%rsi, %rbp, 8), %ymm4         /* i-1 */
    vmovupd (%rdx, %rbp, 8), %ymm5         /* j+1 */
    vmovupd (%rcx, %rbp, 8), %ymm6         /* j-1 */

    vaddpd %ymm4, %ymm3, %ymm7             /* ip1 + im1 */
    vaddpd %ymm5, %ymm7, %ymm7             /* + jp1 */
    vaddpd %ymm6, %ymm7, %ymm7             /* + jm1 */
    vaddpd %ymm1, %ymm7, %ymm7             /* + kp1 */
    vaddpd %ymm2, %ymm7, %ymm7             /* + km1 */

    vmulpd %ymm13, %ymm0, %ymm0            /* 2*center */
    vaddpd %ymm0, %ymm7, %ymm7
    vmulpd %ymm12, %ymm7, %ymm7            /* *0.125 */

    vmovupd %ymm7, (%rax, %rbp, 8)         /* store */

    addq $4, %rbp
    cmpq %r11, %rbp
    jle .Lk_vec_loop_\@

    /* Scalar remainder loop */
.Lk_scalar_loop_\@:
    cmpq %r9, %rbp
    jg .Lk_done_\@

    vmovsd (%r8, %rbp, 8), %xmm0
    vmovsd 8(%r8, %rbp, 8), %xmm1
    vmovsd -8(%r8, %rbp, 8), %xmm2
    vmovsd (%rdi, %rbp, 8), %xmm3
    vmovsd (%rsi, %rbp, 8), %xmm4
    vmovsd (%rdx, %rbp, 8), %xmm5
    vmovsd (%rcx, %rbp, 8), %xmm6

    vaddsd %xmm4, %xmm3, %xmm7
    vaddsd %xmm5, %xmm7, %xmm7
    vaddsd %xmm6, %xmm7, %xmm7
    vaddsd %xmm1, %xmm7, %xmm7
    vaddsd %xmm2, %xmm7, %xmm7

    vmulsd %xmm13, %xmm0, %xmm0
    vaddsd %xmm0, %xmm7, %xmm7
    vmulsd %xmm12, %xmm7, %xmm7

    vmovsd %xmm7, (%rax, %rbp, 8)

    incq %rbp
    jmp .Lk_scalar_loop_\@

.Lk_done_\@:
    popq %rbp                 /* restore j counter */

    /* Advance row pointers by one row (j++) */
    leaq (%r8, %r13, 8), %r8
    leaq (%rdi, %r13, 8), %rdi
    leaq (%rsi, %r13, 8), %rsi
    leaq (%rdx, %r13, 8), %rdx
    leaq (%rcx, %r13, 8), %rcx
    leaq (%rax, %r13, 8), %rax

    incq %rbp
    cmpq %r9, %rbp
    jle .Lj_loop_\@

    /* Update row pointers for next i (i++) */
    pushq %r11                /* save n-5 */
    movq %r8, %r11            /* temp = old src_curr_row */
    movq %rdi, %r8            /* new src_curr_row = old src_ip1_row */
    leaq (%rdi, %r10, 8), %rdi /* new src_ip1_row += plane_stride */
    movq %r11, %rsi           /* new src_im1_row = old src_curr_row */
    leaq (%rdx, %r10, 8), %rdx
    leaq (%rcx, %r10, 8), %rcx
    leaq (%rax, %r10, 8), %rax
    popq %r11                 /* restore n-5 */

    incq %rbx
    cmpq %r9, %rbx
    jle .Li_loop_\@

    popq %r9                  /* restore pass counter */
.endm

heat3d:
    /* Save callee-saved registers */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B */
    movq %rdi, %r12           /* tsteps */
    movq %rsi, %r13           /* n */
    movq %rdx, %r14           /* A */
    movq %rcx, %r15           /* B */

    /* Compute plane_stride_elements = n*n */
    movq %r13, %rax
    imulq %r13, %rax
    movq %rax, %r10           /* r10 = n*n */

    /* Load constants */
    vbroadcastsd c0_125(%rip), %ymm12
    vbroadcastsd c2(%rip), %ymm13

    testq %r12, %r12
    jz .Ldone

.Louter_tstep:
    /* Two passes per time step */
    movl $2, %r9d
.Lpass_loop:
    UPDATE_KERNEL %r14, %r15
    xchgq %r14, %r15
    decl %r9d
    jnz .Lpass_loop

    decq %r12
    jnz .Louter_tstep

.Ldone:
    /* Restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size heat3d, .-heat3d
