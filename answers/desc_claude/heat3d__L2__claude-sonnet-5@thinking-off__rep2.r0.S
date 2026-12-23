/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * for t in 0..tsteps-1:
 *   B[i,j,k] = A[i,j,k] + 0.125*( (A[i+1,j,k]+A[i-1,j,k]-2A[i,j,k])
 *                                +(A[i,j+1,k]+A[i,j-1,k]-2A[i,j,k])
 *                                +(A[i,j,k+1]+A[i,j,k-1]-2A[i,j,k]) )
 *     for 1<=i,j,k<=n-2
 *   A[i,j,k] = same stencil computed from B, written into A
 *     for 1<=i,j,k<=n-2
 *
 * SysV AMD64:
 *   rdi = tsteps
 *   rsi = n
 *   rdx = A
 *   rcx = B
 */

    .text
    .globl heat3d
    .type heat3d,@function

heat3d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp          /* keep 16-byte stack alignment */

    mov     %rdi, %r12         /* r12 = tsteps */
    mov     %rsi, %r13         /* r13 = n */
    mov     %rdx, %r14         /* r14 = A */
    mov     %rcx, %r15         /* r15 = B */

    mov     %r13, %rbx
    imul    %r13, %rbx         /* rbx = n*n */

    vbroadcastsd .Lc0125(%rip), %ymm15   /* 0.125 */
    vbroadcastsd .Lc2(%rip), %ymm14      /* 2.0 */

    test    %r12, %r12
    jle     .Ldone_all

.Ltstep_loop:
    mov     %r14, %rsi
    mov     %r15, %rdi
    call    heat3d_stencil_pass

    mov     %r15, %rsi
    mov     %r14, %rdi
    call    heat3d_stencil_pass

    dec     %r12
    jnz     .Ltstep_loop

.Ldone_all:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size heat3d, .-heat3d

/*
 * heat3d_stencil_pass (internal, not exported)
 *   rsi = src pointer, rdi = dst pointer
 *   r13 = n, rbx = n*n
 *   ymm15 = 0.125 broadcast, ymm14 = 2.0 broadcast
 * Clobbers rax,rcx,rdx,r8,r9,r10,r11,rbp, xmm/ymm0-13
 */
    .type heat3d_stencil_pass,@function
heat3d_stencil_pass:
    push    %rbp
    push    %r11
    push    %r10
    push    %r9
    push    %r8

    lea     -2(%r13), %rbp      /* last interior index = n-2 */
    cmp     $1, %rbp
    jl      .Lpass_ret

    mov     $1, %r8
.Li_loop:
    cmp     %rbp, %r8
    jg      .Lpass_ret

    mov     $1, %r9
.Lj_loop:
    cmp     %rbp, %r9
    jg      .Li_next

    mov     %r8, %rax
    imul    %r13, %rax
    add     %r9, %rax
    imul    %r13, %rax          /* base index for (i,j,0) */

    lea     (%rsi,%rax,8), %r10
    lea     (%rdi,%rax,8), %r11

    mov     $1, %rdx

.Lk_vec_loop:
    mov     %rbp, %rax
    sub     %rdx, %rax
    cmp     $3, %rax
    jl      .Lk_scalar_loop

    lea     (%r10,%rdx,8), %rax

    vmovupd   (%rax), %ymm0
    vmovupd   -8(%rax), %ymm1
    vmovupd   8(%rax), %ymm2

    lea     (%rax,%r13,8), %rcx
    vmovupd   (%rcx), %ymm3
    neg     %r13
    lea     (%rax,%r13,8), %rcx
    vmovupd   (%rcx), %ymm4
    neg     %r13

    lea     (%rax,%rbx,8), %rcx
    vmovupd   (%rcx), %ymm5
    neg     %rbx
    lea     (%rax,%rbx,8), %rcx
    vmovupd   (%rcx), %ymm6
    neg     %rbx

    vaddpd    %ymm1, %ymm2, %ymm7
    vaddpd    %ymm3, %ymm4, %ymm8
    vaddpd    %ymm5, %ymm6, %ymm9
    vaddpd    %ymm7, %ymm8, %ymm7
    vaddpd    %ymm9, %ymm7, %ymm7

    vmulpd    %ymm14, %ymm0, %ymm10   /* 2*center */
    vaddpd    %ymm10, %ymm10, %ymm11  /* 4*center */
    vaddpd    %ymm10, %ymm11, %ymm11  /* 6*center */

    vsubpd    %ymm11, %ymm7, %ymm7
    vmulpd    %ymm15, %ymm7, %ymm7
    vaddpd    %ymm0, %ymm7, %ymm7

    lea     (%r11,%rdx,8), %rcx
    vmovupd   %ymm7, (%rcx)

    add     $4, %rdx
    jmp     .Lk_vec_loop

.Lk_scalar_loop:
    cmp     %rbp, %rdx
    jg      .Lk_done

    lea     (%r10,%rdx,8), %rax

    vmovsd    (%rax), %xmm0
    vmovsd    -8(%rax), %xmm1
    vmovsd    8(%rax), %xmm2

    lea     (%rax,%r13,8), %rcx
    vmovsd    (%rcx), %xmm3
    neg     %r13
    lea     (%rax,%r13,8), %rcx
    vmovsd    (%rcx), %xmm4
    neg     %r13

    lea     (%rax,%rbx,8), %rcx
    vmovsd    (%rcx), %xmm5
    neg     %rbx
    lea     (%rax,%rbx,8), %rcx
    vmovsd    (%rcx), %xmm6
    neg     %rbx

    vaddsd    %xmm1, %xmm2, %xmm7
    vaddsd    %xmm3, %xmm4, %xmm8
    vaddsd    %xmm5, %xmm6, %xmm9
    vaddsd    %xmm7, %xmm8, %xmm7
    vaddsd    %xmm9, %xmm7, %xmm7

    vmulsd    %xmm14, %xmm0, %xmm10
    vaddsd    %xmm10, %xmm10, %xmm11
    vaddsd    %xmm10, %xmm11, %xmm11

    vsubsd    %xmm11, %xmm7, %xmm7
    vmulsd    %xmm15, %xmm7, %xmm7
    vaddsd    %xmm0, %xmm7, %xmm7

    lea     (%r11,%rdx,8), %rcx
    vmovsd    %xmm7, (%rcx)

    inc     %rdx
    jmp     .Lk_scalar_loop

.Lk_done:
    inc     %r9
    jmp     .Lj_loop

.Li_next:
    inc     %r8
    jmp     .Li_loop

.Lpass_ret:
    pop     %r8
    pop     %r9
    pop     %r10
    pop     %r11
    pop     %rbp
    ret
    .size heat3d_stencil_pass, .-heat3d_stencil_pass

    .section .rodata
    .align 32
.Lc0125:
    .double 0.125
.Lc2:
    .double 2.0
