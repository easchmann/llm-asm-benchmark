/* heat3d: 3-D explicit heat equation stencil, x86-64 SysV, AT&T syntax */
/* void heat3d(long tsteps, long n, double *A, double *B); */

    .section .rodata
    .align 8
six_const:
    .double 6.0
    .align 8
eighth_const:
    .double 0.125

    .text
    .globl heat3d
    .type heat3d,@function

/*
 * Persistent registers across the whole function:
 *   r12 = n
 *   r13 = n*n
 *   rbx = n-2  (upper bound, inclusive, for i/j/k loops)
 *   r14 = A
 *   r15 = B
 *   rbp = tsteps counter
 *   ymm14 = broadcast(6.0)
 *   ymm15 = broadcast(0.125)
 *
 * Macro-local scratch (fully clobbered by the macro, caller-saved regs):
 *   rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, ymm0-ymm7, xmm0-xmm7
 */

    .macro STENCIL src, dst
    movq %r12, %r8
    salq $3, %r8            /* r8 = n*8 */
    movq %r13, %r9
    salq $3, %r9            /* r9 = n*n*8 */

    movq $1, %r10            /* i = 1 */
stn_i_\@:
    cmpq %rbx, %r10
    jg   stn_iend_\@

    movq $1, %r11            /* j = 1 */
stn_j_\@:
    cmpq %rbx, %r11
    jg   stn_jend_\@

    /* idx0 = (i*n + j)*n  (index of element (i,j,0)) */
    movq %r10, %rdx
    imulq %r12, %rdx
    addq  %r11, %rdx
    imulq %r12, %rdx

    leaq (\src,%rdx,8), %rax   /* srcbase: pointer to (i,j,0) in src */
    leaq (\dst,%rdx,8), %rsi   /* dstbase: pointer to (i,j,0) in dst */

    movq $1, %rcx              /* k = 1 */
stn_kv_\@:
    movq %rbx, %rdi
    subq %rcx, %rdi
    incq %rdi                 /* rdi = remaining k count (nm2 - k + 1) */
    cmpq $4, %rdi
    jl   stn_ks_\@

    movq %rax, %rdi
    addq %r9, %rdi
    vmovupd (%rdi,%rcx,8), %ymm2   /* right_i = A[i+1,j,k] */
    movq %rax, %rdi
    subq %r9, %rdi
    vmovupd (%rdi,%rcx,8), %ymm1   /* left_i  = A[i-1,j,k] */
    movq %rax, %rdi
    addq %r8, %rdi
    vmovupd (%rdi,%rcx,8), %ymm4   /* right_j = A[i,j+1,k] */
    movq %rax, %rdi
    subq %r8, %rdi
    vmovupd (%rdi,%rcx,8), %ymm3   /* left_j  = A[i,j-1,k] */
    vmovupd -8(%rax,%rcx,8), %ymm5 /* left_k  = A[i,j,k-1] */
    vmovupd  8(%rax,%rcx,8), %ymm6 /* right_k = A[i,j,k+1] */
    vmovupd (%rax,%rcx,8), %ymm0   /* center  = A[i,j,k]   */

    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vaddpd %ymm4, %ymm1, %ymm1
    vaddpd %ymm5, %ymm1, %ymm1
    vaddpd %ymm6, %ymm1, %ymm1     /* ymm1 = sum of six neighbors */
    vmulpd %ymm14, %ymm0, %ymm2    /* ymm2 = center*6 */
    vsubpd %ymm2, %ymm1, %ymm1     /* ymm1 = sum - 6*center */
    vmulpd %ymm15, %ymm1, %ymm1    /* ymm1 *= 0.125 */
    vaddpd %ymm0, %ymm1, %ymm1     /* ymm1 = center + 0.125*diff */

    vmovupd %ymm1, (%rsi,%rcx,8)

    addq $4, %rcx
    jmp  stn_kv_\@

stn_ks_\@:
    cmpq %rbx, %rcx
    jg   stn_kend_\@

    movq %rax, %rdi
    addq %r9, %rdi
    movsd (%rdi,%rcx,8), %xmm2
    movq %rax, %rdi
    subq %r9, %rdi
    movsd (%rdi,%rcx,8), %xmm1
    movq %rax, %rdi
    addq %r8, %rdi
    movsd (%rdi,%rcx,8), %xmm4
    movq %rax, %rdi
    subq %r8, %rdi
    movsd (%rdi,%rcx,8), %xmm3
    movsd -8(%rax,%rcx,8), %xmm5
    movsd  8(%rax,%rcx,8), %xmm6
    movsd (%rax,%rcx,8), %xmm0

    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm6, %xmm1
    movsd %xmm0, %xmm7
    mulsd %xmm14, %xmm7
    subsd %xmm7, %xmm1
    mulsd %xmm15, %xmm1
    addsd %xmm0, %xmm1

    movsd %xmm1, (%rsi,%rcx,8)

    incq %rcx
    jmp  stn_ks_\@

stn_kend_\@:
    incq %r11
    jmp  stn_j_\@
stn_jend_\@:
    incq %r10
    jmp  stn_i_\@
stn_iend_\@:
    .endm

heat3d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbp          /* tsteps */
    movq %rsi, %r12          /* n */
    movq %rdx, %r14          /* A */
    movq %rcx, %r15          /* B */

    movq %r12, %r13
    imulq %r12, %r13         /* n*n */

    movq %r12, %rbx
    subq $2, %rbx             /* n-2 */

    vbroadcastsd six_const(%rip), %ymm14
    vbroadcastsd eighth_const(%rip), %ymm15

tsteps_loop:
    cmpq $0, %rbp
    jle  tsteps_end

    STENCIL %r14, %r15        /* A -> B */
    STENCIL %r15, %r14        /* B -> A */

    decq %rbp
    jmp  tsteps_loop

tsteps_end:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size heat3d, .-heat3d
