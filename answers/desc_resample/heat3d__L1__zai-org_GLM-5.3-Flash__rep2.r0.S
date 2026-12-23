/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * 5- and 7-point stencil: for both half-steps,
 *   dst[c] = c + 0.125*(src[i+1]-2c+src[i-1])
 *              + 0.125*(src[j+1]-2c+src[j-1])
 *              + 0.125*(src[k+1]-2c+src[k-1])
 * applied to all interior points (1 <= i,j,k <= n-2).
 *
 * Layout: element (i,j,k) at index (i*n+j)*n+k.
 *
 * The k-direction is vectorized with AVX2, 4 k-values per iteration
 * (z-neighbors obtained by lane permutes), scalar remainder for the
 * last <4 points.  The evaluation order per axis matches the scalar
 * formula exactly.
 *
 * GNU as, AT&T syntax, System V AMD64.
 */
    .text
    .globl  heat3d
    .type   heat3d, @function
    .p2align 4

/*
 * Macro STENCIL SRC, DST
 *   Performs one full half-step: DST[i][j][k] <- stencil of SRC.
 *   %rsi must hold n.
 *   Clobbers: rax,rcx,rdx,rdi,r8,r9,r10,r11,r14,r15,rbp, ymm0-6
 *   Preserves: SRC, DST, rbx, r12, r13, rsi, ymm7 (0.125 constant)
 */
.macro STENCIL SRC, DST
    mov     %rsi, %rax
    imul    %rsi, %rax              /* rax = n*n */
    mov     %rax, %r10
    shl     $3, %r10                /* r10 = 8*n*n   (byte offset +1 in i) */
    mov     %r10, %r11
    neg     %r11                    /* r11 = -8*n*n  (byte offset -1 in i) */
    mov     %rsi, %r9
    shl     $3, %r9                 /* r9  = 8*n     (byte offset +1 in j) */
    mov     %r9, %r15
    neg     %r15                    /* r15 = -8*n    (byte offset -1 in j) */

    lea     (\SRC,%r10), %rbp       /* rbp = &SRC[1][0][0] */
    lea     (\DST,%r10), %rdx       /* rdx = &DST[1][0][0] */
    lea     -2(%rsi), %rdi          /* i counter = n-2 */
1:
    lea     -2(%rsi), %r14          /* j counter = n-2 */
2:
    lea     8(%rbp,%r9), %rax       /* rax = &SRC[i][j][1] */
    lea     8(%rdx,%r9), %r8        /* r8  = &DST[i][j][1] */
    lea     -2(%rsi), %rcx          /* k counter = n-2 */
3:
    cmp     $4, %rcx
    jb      4f
    /* ---- AVX2: compute 4 consecutive k-values ---- */
    vmovupd -8(%rax), %ymm4         /* va: elements k-1..k+2 */
    vmovupd  (%rax), %ymm5          /* vb: elements k..k+3   (centers) */
    vmovupd  8(%rax), %ymm6         /* vc: elements k+1..k+4 */
    vmovapd  %ymm5, %ymm0           /* center */
    vaddpd   %ymm5, %ymm5, %ymm2    /* 2*center */

    /* i-axis: +0.125*(A[i+1][j][k] - 2c + A[i-1][j][k]) */
    vmovupd  (%rax,%r10), %ymm1
    vsubpd   %ymm2, %ymm1, %ymm1
    vmovupd  (%rax,%r11), %ymm3
    vaddpd   %ymm3, %ymm1, %ymm1
    vmulpd   %ymm7, %ymm1, %ymm1
    vaddpd   %ymm1, %ymm0, %ymm0

    /* j-axis: +0.125*(A[i][j+1][k] - 2c + A[i][j-1][k]) */
    vmovupd  (%rax,%r9), %ymm1
    vsubpd   %ymm2, %ymm1, %ymm1
    vmovupd  (%rax,%r15), %ymm3
    vaddpd   %ymm3, %ymm1, %ymm1
    vmulpd   %ymm7, %ymm1, %ymm1
    vaddpd   %ymm1, %ymm0, %ymm0

    /* k-axis: neighbors via lane shifts of vb */
    vpermq   $0x39, %ymm5, %ymm3    /* up:   (vb1,vb2,vb3, -) */
    vblendpd $0x08, %ymm6, %ymm3, %ymm3   /* lane3 = vc3 = k+4 */
    vpermq   $0x90, %ymm5, %ymm1    /* down: (-, vb0,vb1,vb2) */
    vblendpd $0x01, %ymm4, %ymm1, %ymm1   /* lane0 = va0 = k-1 */
    vsubpd   %ymm2, %ymm3, %ymm3
    vaddpd   %ymm1, %ymm3, %ymm3
    vmulpd   %ymm7, %ymm3, %ymm3
    vaddpd   %ymm3, %ymm0, %ymm0

    vmovupd  %ymm0, (%r8)

    add     $32, %rax
    add     $32, %r8
    sub     $4, %rcx
    jmp     3b
4:
    /* ---- scalar remainder (0..3 elements) ---- */
    test    %rcx, %rcx
    jz      5f
    vmovsd  (%rax), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm2     /* 2c */
    vmovsd  (%rax,%r10), %xmm1
    vsubsd  %xmm2, %xmm1, %xmm1
    vaddsd  (%rax,%r11), %xmm1, %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%rax,%r9), %xmm1
    vsubsd  %xmm2, %xmm1, %xmm1
    vaddsd  (%rax,%r15), %xmm1, %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  8(%rax), %xmm1
    vsubsd  %xmm2, %xmm1, %xmm1
    vaddsd  -8(%rax), %xmm1, %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8)
    add     $8, %rax
    add     $8, %r8
    dec     %rcx
    jnz     4b
5:
    dec     %r14
    jnz     2b
    add     %r10, %rbp
    add     %r10, %rdx
    dec     %rdi
    jnz     1b
.endm

heat3d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rbx              /* rbx = tsteps */
    mov     %rdx, %r12              /* r12 = A */
    mov     %rcx, %r13              /* r13 = B */
    /* %rsi = n, kept throughout */
    vbroadcastsd const125(%rip), %ymm7   /* ymm7 = 0.125 */

.Ltime_step:
    STENCIL %r12, %r13              /* B[i][j][k] <- f(A) */
    STENCIL %r13, %r12              /* A[i][j][k] <- f(B) */
    dec     %rbx
    jnz     .Ltime_step

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   heat3d, . - heat3d

    .section .rodata
    .balign 8
const125:
    .double 0.125

    .section .note.GNU-stack,"",@progbits
