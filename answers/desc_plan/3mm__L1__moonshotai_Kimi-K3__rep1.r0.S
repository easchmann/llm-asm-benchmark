/* mm3: three chained matrix multiplies (row-major, double precision)
 *
 *   E = A*B   (ni x nk) * (nk x nj)   -> E is ni x nj
 *   F = C*D   (nj x nm) * (nm x nl)   -> F is nj x nl
 *   G = E*F   (ni x nj) * (nj x nl)   -> G is ni x nl
 *
 * System V AMD64 argument layout:
 *   rdi=ni  rsi=nj  rdx=nk  rcx=nl  r8=nm  r9=E
 *   [rbp+16]=A  [rbp+24]=B  [rbp+32]=F  [rbp+40]=C  [rbp+48]=D  [rbp+56]=G
 *
 * ISA: AVX (256-bit) + VEX scalar ops only.  No FMA, no AVX-512, no calls.
 */

    .text

/* Inlined matmul template:  Z(m x n) = X(m x kdim) * Y(kdim x n)
 * Arguments are arbitrary 64-bit memory operands holding: m, kdim, n,
 * X base, Y base, Z base.
 *
 * Register roles inside the template:
 *   rbx = i            r8  = m            r12 = j
 *   rcx = n            r13 = k            rdx = kdim
 *   r14 = xrow         rdi = zrow         rsi = Y base
 *   r9  = 8*n          r10 = 8*kdim       r11 = xptr   r15 = yptr
 *   rax = nvec = n & -4
 *   ymm0 = 4x accumulator, ymm1 = broadcast X[i][k], ymm2 = Y block
 *   xmm0/xmm1 = scalar tail accumulator / temporaries
 */
.macro MATMUL msrc, kdsrc, nsrc, xsrc, ysrc, zsrc
    mov \msrc,  %r8              /* m                            */
    mov \kdsrc, %rdx             /* kdim                         */
    mov \nsrc,  %rcx             /* n                            */
    mov \xsrc,  %r14             /* xrow = X                     */
    mov \ysrc,  %rsi             /* Y base                       */
    mov \zsrc,  %rdi             /* zrow = Z                     */
    lea (,%rcx,8), %r9           /* byte stride of Y and Z rows  */
    lea (,%rdx,8), %r10          /* byte stride of X rows        */
    mov %rcx, %rax
    and $-4, %rax                /* nvec: largest mult of 4 <= n */
    xor %ebx, %ebx               /* i = 0                        */
.Lmm_i\@:
    cmp %r8, %rbx
    jge .Lmm_i_done\@
    xor %r12d, %r12d             /* j = 0                        */

    /* ---- vector j loop: columns j..j+3, j < nvec ---- */
.Lmm_jv\@:
    cmp %rax, %r12
    jge .Lmm_jv_done\@
    vxorpd %ymm0, %ymm0, %ymm0   /* acc = 0                      */
    mov %r14, %r11               /* xptr = &X[i][0]              */
    lea (%rsi,%r12,8), %r15      /* yptr = &Y[0][j]              */
    xor %r13d, %r13d             /* k = 0                        */
.Lmm_kv\@:
    cmp %rdx, %r13
    jge .Lmm_kv_done\@
    vbroadcastsd (%r11), %ymm1   /* X[i][k] in all 4 lanes       */
    vmovupd (%r15), %ymm2        /* Y[k][j..j+3]                 */
    vmulpd %ymm2, %ymm1, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0   /* acc += X[i][k] * Y[k][j..]   */
    add $8, %r11                 /* next X[i][k]                 */
    add %r9, %r15                /* next row of Y, same columns  */
    inc %r13
    jmp .Lmm_kv\@
.Lmm_kv_done\@:
    vmovupd %ymm0, (%rdi,%r12,8) /* Z[i][j..j+3] = acc           */
    add $4, %r12
    jmp .Lmm_jv\@
.Lmm_jv_done\@:

    /* ---- scalar tail loop: columns nvec .. n-1 (0..3 of them) ---- */
.Lmm_js\@:
    cmp %rcx, %r12
    jge .Lmm_js_done\@
    vxorpd %xmm0, %xmm0, %xmm0   /* acc = 0                      */
    mov %r14, %r11               /* xptr = &X[i][0]              */
    lea (%rsi,%r12,8), %r15      /* yptr = &Y[0][j]              */
    xor %r13d, %r13d             /* k = 0                        */
.Lmm_ks\@:
    cmp %rdx, %r13
    jge .Lmm_ks_done\@
    vmovsd (%r11), %xmm1         /* X[i][k]                      */
    vmulsd (%r15), %xmm1, %xmm1  /* X[i][k] * Y[k][j]            */
    vaddsd %xmm1, %xmm0, %xmm0   /* acc += ...                   */
    add $8, %r11
    add %r9, %r15
    inc %r13
    jmp .Lmm_ks\@
.Lmm_ks_done\@:
    vmovsd %xmm0, (%rdi,%r12,8)  /* Z[i][j] = acc                */
    inc %r12
    jmp .Lmm_js\@
.Lmm_js_done\@:

    add %r10, %r14               /* xrow += 8*kdim               */
    add %r9,  %rdi               /* zrow += 8*n                  */
    inc %rbx
    jmp .Lmm_i\@
.Lmm_i_done\@:
.endm

    .p2align 4
    .globl mm3
    .type mm3, @function
mm3:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $56, %rsp                /* six 8-byte locals (+ 8 pad)  */

    /* spill the six register arguments; stack args stay at [rbp+16..56] */
    mov %rdi, -48(%rbp)          /* ni */
    mov %rsi, -56(%rbp)          /* nj */
    mov %rdx, -64(%rbp)          /* nk */
    mov %rcx, -72(%rbp)          /* nl */
    mov %r8,  -80(%rbp)          /* nm */
    mov %r9,  -88(%rbp)          /* E  */

    /* Phase 1: E = A*B    m=ni, kdim=nk, n=nj,  X=A,       Y=B,       Z=E */
    MATMUL -48(%rbp), -64(%rbp), -56(%rbp), 16(%rbp), 24(%rbp), -88(%rbp)

    /* Phase 2: F = C*D    m=nj, kdim=nm, n=nl,  X=C,       Y=D,       Z=F */
    MATMUL -56(%rbp), -80(%rbp), -72(%rbp), 40(%rbp), 48(%rbp), 32(%rbp)

    /* Phase 3: G = E*F    m=ni, kdim=nj, n=nl,  X=E,       Y=F,       Z=G */
    MATMUL -48(%rbp), -56(%rbp), -72(%rbp), -88(%rbp), 32(%rbp), 56(%rbp)

    vzeroupper
    add $56, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    .size mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
