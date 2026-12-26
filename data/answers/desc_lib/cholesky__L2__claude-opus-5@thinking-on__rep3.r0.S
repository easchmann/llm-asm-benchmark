    .text
    .globl  cholesky
    .type   cholesky, @function

/* ---------------------------------------------------------------
   DOT2:  computes two dot products sharing one operand.

     in:  %rax = p1, %rcx = p2, %rdx = pj, %r10 = count (doubles)
     out: %xmm0 = dot(p1,pj), %xmm1 = dot(p2,pj)
     clobbers: %rax %rcx %rdx %r10, %ymm0-%ymm9
   --------------------------------------------------------------- */
    .macro DOT2
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3

    sub     $8, %r10
    js      2f
1:                                  /* 8 doubles per iteration */
    vmovupd (%rdx), %ymm4
    vmovupd 32(%rdx), %ymm5
    vmulpd  (%rax), %ymm4, %ymm6
    vmulpd  32(%rax), %ymm5, %ymm7
    vmulpd  (%rcx), %ymm4, %ymm8
    vmulpd  32(%rcx), %ymm5, %ymm9
    vaddpd  %ymm6, %ymm0, %ymm0
    vaddpd  %ymm7, %ymm1, %ymm1
    vaddpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm9, %ymm3, %ymm3
    add     $64, %rax
    add     $64, %rcx
    add     $64, %rdx
    sub     $8, %r10
    jns     1b
2:
    add     $8, %r10
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2

    cmp     $4, %r10                /* one 4-wide step */
    jl      3f
    vmovupd (%rdx), %ymm4
    vmulpd  (%rax), %ymm4, %ymm6
    vmulpd  (%rcx), %ymm4, %ymm8
    vaddpd  %ymm6, %ymm0, %ymm0
    vaddpd  %ymm8, %ymm2, %ymm2
    add     $32, %rax
    add     $32, %rcx
    add     $32, %rdx
    sub     $4, %r10
3:
    vextractf128 $1, %ymm0, %xmm1   /* horizontal sums */
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    test    %r10, %r10              /* scalar tail */
    jz      5f
4:
    vmovsd  (%rdx), %xmm4
    vmulsd  (%rax), %xmm4, %xmm6
    vmulsd  (%rcx), %xmm4, %xmm8
    vaddsd  %xmm6, %xmm0, %xmm0
    vaddsd  %xmm8, %xmm2, %xmm2
    add     $8, %rax
    add     $8, %rcx
    add     $8, %rdx
    dec     %r10
    jnz     4b
5:
    vmovapd %xmm2, %xmm1
    .endm

/* ---------------------------------------------------------------
   long cholesky(long n /*rdi*/, double *A /*rsi*/)

   register map:
     %rsi = nbytes = n*8        %rbx = end = A + n*n*8
     %r11 = row j pointer       %r12 = jbytes = j*8
     %r13 = row i pointer       %r14 = row i+1 pointer
     %xmm14 = L[j][j]
   --------------------------------------------------------------- */
cholesky:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    mov     %rdi, %rax
    shl     $3, %rax                /* nbytes = n*8            */
    mov     %rdi, %rcx
    imul    %rax, %rcx              /* n*n*8                   */
    mov     %rsi, %r11              /* rowj = A                */
    lea     (%rsi,%rcx,1), %rbx     /* end                     */
    mov     %rax, %rsi              /* nbytes                  */
    xor     %r12d, %r12d            /* j = 0                   */

.Ljloop:
    /* ---- diagonal: s = A[j][j] - dot(rowj,rowj) ---- */
    mov     %r11, %rax
    mov     %r11, %rcx
    mov     %r11, %rdx
    mov     %r12, %r10
    shr     $3, %r10                /* count = j               */
    DOT2
    vmovsd  (%r11,%r12,1), %xmm5
    vsubsd  %xmm0, %xmm5, %xmm5
    vxorpd  %xmm6, %xmm6, %xmm6
    vucomisd %xmm6, %xmm5
    jbe     .Lfail                  /* s <= 0 or NaN           */
    vsqrtsd %xmm5, %xmm5, %xmm14
    vmovsd  %xmm14, (%r11,%r12,1)

    /* ---- subdiagonal rows, two at a time ---- */
    lea     (%r11,%rsi,1), %r13     /* rowi = rowj + nbytes    */
.Lpair:
    lea     (%r13,%rsi,1), %r14     /* rowi2                   */
    cmp     %rbx, %r14
    jae     .Lodd
    mov     %r13, %rax
    mov     %r14, %rcx
    mov     %r11, %rdx
    mov     %r12, %r10
    shr     $3, %r10
    DOT2
    vmovsd  (%r13,%r12,1), %xmm5
    vsubsd  %xmm0, %xmm5, %xmm5
    vdivsd  %xmm14, %xmm5, %xmm5
    vmovsd  %xmm5, (%r13,%r12,1)
    vmovsd  (%r14,%r12,1), %xmm6
    vsubsd  %xmm1, %xmm6, %xmm6
    vdivsd  %xmm14, %xmm6, %xmm6
    vmovsd  %xmm6, (%r14,%r12,1)
    lea     (%r14,%rsi,1), %r13
    jmp     .Lpair
.Lodd:
    cmp     %rbx, %r13
    jae     .Lnextj
    mov     %r13, %rax
    mov     %r13, %rcx
    mov     %r11, %rdx
    mov     %r12, %r10
    shr     $3, %r10
    DOT2
    vmovsd  (%r13,%r12,1), %xmm5
    vsubsd  %xmm0, %xmm5, %xmm5
    vdivsd  %xmm14, %xmm5, %xmm5
    vmovsd  %xmm5, (%r13,%r12,1)

.Lnextj:
    add     $8, %r12
    add     %rsi, %r11
    cmp     %rbx, %r11
    jb      .Ljloop

    xor     %eax, %eax
    jmp     .Lret

.Lfail:
    mov     %r12, %rax
    shr     $3, %rax
    inc     %rax                    /* return j+1              */

.Lret:
    vzeroupper
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
