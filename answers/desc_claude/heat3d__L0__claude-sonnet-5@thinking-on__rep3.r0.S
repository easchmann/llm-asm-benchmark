/* heat3d.S - x86-64 AT&T syntax, SysV ABI, AVX implementation */

    .section .rodata
    .align 8
const_0125:
    .double 0.125
const_6:
    .double 6.0

    .text
    .globl heat3d
    .type heat3d,@function

/* ------------------------------------------------------------------
   Macro SWEEP src, dst
   Performs one full interior sweep:
       dst[i,j,k] = src[i,j,k] + 0.125*(sum of 6 neighbors - 6*src[i,j,k])
   for 1 <= i,j,k <= n-2.

   Register usage inside the macro:
     r12 = n                (read only)
     r13 = A pointer        (read only, used only via \src/\dst substitution)
     r14 = B pointer        (read only, used only via \src/\dst substitution)
     r15 = tsteps counter   (untouched, outer loop control)
     r8  = i
     r9  = j
     r11 = n-2  (upper bound for i, j and k, also used as loop trip helper)
     rbp = stride_i  = n*n*8 (bytes)
     rcx = -stride_i
     rbx = stride_j  = n*8   (bytes)
     rax = -stride_j
     rsi = pointer to src[i,j,0]
     rdi = pointer to dst[i,j,0]
     rdx = k (element index, 1-based)
     r10 = scratch / temp pointer
     ymm14 = broadcast 0.125  (set up once in caller, read only)
     ymm15 = broadcast 6.0    (set up once in caller, read only)
   ------------------------------------------------------------------ */
    .macro SWEEP src, dst
    movq    %r12, %rbp
    imulq   %r12, %rbp
    shlq    $3, %rbp            /* rbp = n*n*8 */
    movq    %rbp, %rcx
    negq    %rcx                /* rcx = -(n*n*8) */

    movq    %r12, %rbx
    shlq    $3, %rbx            /* rbx = n*8 */
    movq    %rbx, %rax
    negq    %rax                /* rax = -(n*8) */

    movq    %r12, %r11
    subq    $2, %r11            /* r11 = n-2 (inclusive upper bound) */

    movq    $1, %r8             /* i = 1 */
.Lsw\@_iloop:
    cmpq    %r11, %r8
    jg      .Lsw\@_idone

    movq    $1, %r9             /* j = 1 */
.Lsw\@_jloop:
    cmpq    %r11, %r9
    jg      .Lsw\@_jdone

    /* r10 = (i*n + j)*n  -> element offset of [i,j,0] */
    movq    %r8, %r10
    imulq   %r12, %r10
    addq    %r9, %r10
    imulq   %r12, %r10

    leaq    (\src,%r10,8), %rsi
    leaq    (\dst,%r10,8), %rdi

    movq    $1, %rdx             /* k = 1 */

.Lsw\@_kvec:
    movq    %r11, %r10
    subq    %rdx, %r10
    incq    %r10                 /* remaining = n-2 - k + 1 */
    cmpq    $4, %r10
    jl      .Lsw\@_kscalar

    leaq    (%rsi,%rdx,8), %r10  /* center ptr (src) */

    vmovupd (%r10), %ymm0            /* center */
    vmovupd -8(%r10), %ymm1          /* k-1 */
    vmovupd 8(%r10), %ymm2           /* k+1 */
    vmovupd (%r10,%rbp), %ymm3       /* i+1 */
    vmovupd (%r10,%rcx), %ymm4       /* i-1 */
    vmovupd (%r10,%rbx), %ymm5       /* j+1 */
    vmovupd (%r10,%rax), %ymm6       /* j-1 */

    vaddpd  %ymm1, %ymm2, %ymm7      /* left+right */
    vaddpd  %ymm3, %ymm4, %ymm8      /* ip1+im1 */
    vaddpd  %ymm5, %ymm6, %ymm9      /* jp1+jm1 */
    vaddpd  %ymm7, %ymm8, %ymm7
    vaddpd  %ymm9, %ymm7, %ymm7      /* ymm7 = sum of 6 neighbors */

    vmulpd  %ymm15, %ymm0, %ymm8     /* ymm8 = 6*center */
    vsubpd  %ymm8, %ymm7, %ymm7      /* ymm7 = sum6 - 6*center */
    vmulpd  %ymm14, %ymm7, %ymm7     /* *0.125 */
    vaddpd  %ymm0, %ymm7, %ymm7      /* + center */

    leaq    (%rdi,%rdx,8), %r10
    vmovupd %ymm7, (%r10)

    addq    $4, %rdx
    jmp     .Lsw\@_kvec

.Lsw\@_kscalar:
    cmpq    %r11, %rdx
    jg      .Lsw\@_kdone

    leaq    (%rsi,%rdx,8), %r10

    vmovsd  (%r10), %xmm0
    vmovsd  -8(%r10), %xmm1
    vmovsd  8(%r10), %xmm2
    vmovsd  (%r10,%rbp), %xmm3
    vmovsd  (%r10,%rcx), %xmm4
    vmovsd  (%r10,%rbx), %xmm5
    vmovsd  (%r10,%rax), %xmm6

    vaddsd  %xmm1, %xmm2, %xmm7
    vaddsd  %xmm3, %xmm4, %xmm8
    vaddsd  %xmm5, %xmm6, %xmm9
    vaddsd  %xmm7, %xmm8, %xmm7
    vaddsd  %xmm9, %xmm7, %xmm7

    vmulsd  %xmm15, %xmm0, %xmm8
    vsubsd  %xmm8, %xmm7, %xmm7
    vmulsd  %xmm14, %xmm7, %xmm7
    vaddsd  %xmm0, %xmm7, %xmm7

    leaq    (%rdi,%rdx,8), %r10
    vmovsd  %xmm7, (%r10)

    incq    %rdx
    jmp     .Lsw\@_kscalar

.Lsw\@_kdone:
    incq    %r9
    jmp     .Lsw\@_jloop

.Lsw\@_jdone:
    incq    %r8
    jmp     .Lsw\@_iloop

.Lsw\@_idone:
    .endm

/* ------------------------------------------------------------------
   void heat3d(long tsteps, long n, double *A, double *B)
       rdi = tsteps, rsi = n, rdx = A, rcx = B
   ------------------------------------------------------------------ */
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15      /* tsteps */
    movq    %rsi, %r12      /* n */
    movq    %rdx, %r13      /* A */
    movq    %rcx, %r14      /* B */

    vbroadcastsd const_0125(%rip), %ymm14
    vbroadcastsd const_6(%rip), %ymm15

    testq   %r15, %r15
    jle     .Lepilogue

.Ltloop:
    SWEEP   %r13, %r14       /* A -> B */
    SWEEP   %r14, %r13       /* B -> A */
    decq    %r15
    jnz     .Ltloop

.Lepilogue:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size heat3d, .-heat3d
