    .text
    .globl fwd_bwd_apply
    .type   fwd_bwd_apply, @function

/* void fwd_bwd_apply(const double *w,  // rdi
                      double       *g,  // rsi
                      const double *M,  // rdx
                      long         cols,// rcx
                      double       *h,  // r8
                      const double *z,  // r9
                      long         rows)// 8(%rsp) on entry
   M is rows x cols, column-major: M(i,j) = M[j*rows + i]
   g = M  * w   (rows elements)
   h = M^T* z   (cols elements)                                      */

fwd_bwd_apply:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    56(%rsp), %r10          /* r10 = rows */

/* ---------------- g[0..rows-1] = 0 ---------------- */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
    movq    %r10, %r11
    andq    $-4, %r11
.Lzero_vec:
    cmpq    %r11, %rax
    jge     .Lzero_tail
    vmovupd %ymm0, (%rsi,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_vec
.Lzero_tail:
    cmpq    %r10, %rax
    jge     .Lzero_done
    vmovsd  %xmm0, (%rsi,%rax,8)
    incq    %rax
    jmp     .Lzero_tail
.Lzero_done:

/* ---------------- loop over columns ---------------- */
    movq    %r10, %r14
    shlq    $3, %r14                /* r14 = rows*8  (column stride) */
    movq    %rdx, %r13              /* r13 = &M[0,j] */
    xorq    %r12, %r12              /* r12 = j */

    movq    %r10, %r15
    andq    $-8, %r15               /* rows rounded down to 8 */
    movq    %r10, %rbp
    andq    $-4, %rbp               /* rows rounded down to 4 */

.Lcol_loop:
    cmpq    %rcx, %r12
    jge     .Ldone

    vbroadcastsd (%rdi,%r12,8), %ymm0   /* ymm0 = w[j] x4 */
    vxorpd  %ymm1, %ymm1, %ymm1         /* dot acc 0 */
    vxorpd  %ymm2, %ymm2, %ymm2         /* dot acc 1 */
    xorq    %rax, %rax                  /* i = 0 */

/* ---- 8 doubles per iteration ---- */
.Li8:
    cmpq    %r15, %rax
    jge     .Li4
    vmovupd (%r13,%rax,8),   %ymm3      /* M col chunk A */
    vmovupd 32(%r13,%rax,8), %ymm4      /* M col chunk B */
    vmovupd (%rsi,%rax,8),   %ymm5      /* g chunk A */
    vmovupd 32(%rsi,%rax,8), %ymm6      /* g chunk B */
    vmulpd  %ymm0, %ymm3, %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5
    vmulpd  %ymm0, %ymm4, %ymm7
    vaddpd  %ymm7, %ymm6, %ymm6
    vmovupd %ymm5, (%rsi,%rax,8)
    vmovupd %ymm6, 32(%rsi,%rax,8)
    vmulpd  (%r9,%rax,8),   %ymm3, %ymm7
    vaddpd  %ymm7, %ymm1, %ymm1
    vmulpd  32(%r9,%rax,8), %ymm4, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2
    addq    $8, %rax
    jmp     .Li8

/* ---- 4 doubles ---- */
.Li4:
    cmpq    %rbp, %rax
    jge     .Lreduce
    vmovupd (%r13,%rax,8), %ymm3
    vmovupd (%rsi,%rax,8), %ymm5
    vmulpd  %ymm0, %ymm3, %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5
    vmovupd %ymm5, (%rsi,%rax,8)
    vmulpd  (%r9,%rax,8), %ymm3, %ymm7
    vaddpd  %ymm7, %ymm1, %ymm1
    addq    $4, %rax
    jmp     .Li4

/* ---- horizontal sum of the two accumulators ---- */
.Lreduce:
    vaddpd  %ymm2, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1         /* xmm1[0] = partial dot */

/* ---- scalar remainder ---- */
.Lis:
    cmpq    %r10, %rax
    jge     .Lstore_h
    vmovsd  (%r13,%rax,8), %xmm3
    vmovsd  (%rsi,%rax,8), %xmm5
    vmulsd  %xmm0, %xmm3, %xmm7
    vaddsd  %xmm7, %xmm5, %xmm5
    vmovsd  %xmm5, (%rsi,%rax,8)
    vmulsd  (%r9,%rax,8), %xmm3, %xmm7
    vaddsd  %xmm7, %xmm1, %xmm1
    incq    %rax
    jmp     .Lis

.Lstore_h:
    vmovsd  %xmm1, (%r8,%r12,8)
    addq    %r14, %r13
    incq    %r12
    jmp     .Lcol_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   fwd_bwd_apply, .-fwd_bwd_apply
    .section .note.GNU-stack,"",@progbits
