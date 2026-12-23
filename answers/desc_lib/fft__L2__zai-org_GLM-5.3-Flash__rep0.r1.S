/*  fft(long n, const double *tw, const double *x, double *y)

    GNU as, AT&T syntax, x86-64 System V.

    Radix-2 DIT FFT:
      1) y[bitrev(j)] = x[j]
      2) pass with block size 2 (twiddle = 1)
      3) stages with block size m = 4,8,...,n:
           for each block p, j = 0..m/2-1:
             w = tw[(n/m)*j]           (index < n/2)
             y[p+j]   = a + w*b
             y[p+j+h] = a - w*b        (h = m/2)
*/
    .text
    .globl  fft
    .type   fft, @function
    .align  16
fft:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    cmp     $1, %rdi
    je      .Ln1

    lea     (%rdi,%rdi), %rbp          /* rbp = 2n (doubles) */

/* ---------- 1) bit-reversed copy y[rev(j)] = x[j] ----------
   rbx = 2*j (doubles), r9 = 2*rev(j) (doubles), r10 = 2*bit = n.
   Standard bit-reversed counter increment.                    */
    mov     %rdi, %r10
    xor     %ebx, %ebx
    xor     %r9d, %r9d
.Lcopy:
    vmovups (%rdx,%rbx,8), %xmm0
    vmovups %xmm0, (%rcx,%r9,8)
    add     $2, %rbx
    cmp     %rbp, %rbx
    jae     .Lcopydone
    mov     %r10, %rax
.Lbrl:
    test    %rax, %r9
    jz      .Lbre
    xor     %rax, %r9
    shr     $1, %rax
    jmp     .Lbrl
.Lbre:
    xor     %rax, %r9
    jmp     .Lcopy
.Lcopydone:

/* ---------- 2) first pass: m = 2, w = 1 ----------
   One butterfly per 4 doubles (= 2 complexes):
   v = [a_r a_i b_r b_i]; out = [a+b , a-b]                     */
    xor     %ebx, %ebx
.Lm2:
    vmovupd (%rcx,%rbx,8), %ymm0
    vperm2f128 $1, %ymm0, %ymm0, %ymm1      /* swap halves:  [b , a]   */
    vaddpd  %ymm1, %ymm0, %ymm2             /* [a+b , a+b]             */
    vsubpd  %ymm1, %ymm0, %ymm3             /* [a-b , b-a]             */
    vperm2f128 $0x20, %ymm3, %ymm2, %ymm0   /* [a+b lane0 , a-b lane0] */
    vmovupd %ymm0, (%rcx,%rbx,8)
    add     $4, %rbx
    cmp     %rbp, %rbx
    jb      .Lm2

/* ---------- 3) generic stages, m = 4 .. n ----------
   Per-stage constants:
     r13 = 16*h = 8*m        (a->b byte offset; also block-a length)
     r14 = 2*m               (block step in double index)
     r15 = 16*ws             (byte jump in tw to twiddle of j+1)
     r12 = 32*ws             (byte jump in tw per j-pair)
   Inner loop: 2 complexes per iteration (j and j+1).
   rbx = P (double index of block start), rbp = 2n end.          */
    cmp     $4, %rdi
    jb      .Ldone

    mov     %rdi, %r15
    shl     $2, %r15                     /* 16*(n/4)                */
    mov     %rdi, %r12
    shl     $3, %r12                     /* 32*(n/4)                */
    mov     $32, %r13d                   /* 8*4                     */
    mov     $8,  %r14d                   /* 2*4                     */
    xor     %ebx, %ebx                   /* P = 0                   */

.Lstage:
    cmp     $16, %r15                    /* ws == 1  <=>  r15 == 16 */
    je      .LstageS

/* ---- strided-twiddle path (ws > 1): broadcast loads + blend ---- */
.LstageW:
.LbW:
    lea     (%rcx,%rbx,8), %r9           /* pa = y + 8*P            */
    lea     (%r9,%r13), %r8              /* end of a's = start of b's */
    mov     %r8, %r10                    /* pb                      */
    xor     %r11d, %r11d                 /* wq = 0 (byte off in tw) */
.LjW:
    lea     (%rsi,%r11), %rax
    vbroadcastsd (%rax), %ymm6            /* wr_j                    */
    vbroadcastsd 8(%rax), %ymm7           /* wi_j                    */
    vbroadcastsd (%rax,%r15), %ymm2       /* wr_{j+1}                */
    vbroadcastsd 8(%rax,%r15), %ymm3      /* wi_{j+1}                */
    vblendpd $0x0c, %ymm2, %ymm6, %ymm6   /* wR = [wrj,wrj,wr1,wr1]  */
    vblendpd $0x0c, %ymm3, %ymm7, %ymm7   /* wI = [wij,wij,wi1,wi1]  */
    vmovupd (%r9), %ymm0                  /* a (2 complexes)         */
    vmovupd (%r10), %ymm1                  /* b                       */
    vmovddup %ymm1, %ymm2                 /* bR = [br0,br0,br1,br1]  */
    vpermilpd $0x0f, %ymm1, %ymm3         /* bI = [bi0,bi0,bi1,bi1]  */
    vmulpd  %ymm7, %ymm3, %ymm9           /* bI*wI                   */
    vmulpd  %ymm6, %ymm2, %ymm4           /* bR*wR                   */
    vsubpd  %ymm9, %ymm4, %ymm4           /* real(t)                 */
    vmulpd  %ymm6, %ymm3, %ymm5           /* bI*wR                   */
    vmulpd  %ymm7, %ymm2, %ymm9           /* bR*wI                   */
    vaddpd  %ymm9, %ymm5, %ymm5           /* imag(t)                 */
    vunpcklpd %ymm5, %ymm4, %ymm8         /* t = [re,im] interleaved */
    vaddpd  %ymm8, %ymm0, %ymm9           /* a + t                   */
    vsubpd  %ymm8, %ymm0, %ymm10          /* a - t                   */
    vmovupd %ymm9, (%r9)
    vmovupd %ymm10, (%r10)
    add     $32, %r9
    add     $32, %r10
    add     %r12, %r11
    cmp     %r8, %r9
    jb      .LjW
    add     %r14, %rbx
    cmp     %rbp, %rbx
    jb      .LbW
    jmp     .Ladv

/* ---- contiguous-twiddle path (ws == 1, last stage) ---- */
.LstageS:
.LbS:
    lea     (%rcx,%rbx,8), %r9
    lea     (%r9,%r13), %r8
    mov     %r8, %r10
    xor     %r11d, %r11d
.LjS:
    vmovupd (%rsi,%r11), %ymm9            /* [wrj,wij,wr1,wi1]       */
    vmovddup %ymm9, %ymm6                 /* wR                      */
    vpermilpd $0x0f, %ymm9, %ymm7         /* wI                      */
    vmovupd (%r9), %ymm0
    vmovupd (%r10), %ymm1
    vmovddup %ymm1, %ymm2
    vpermilpd $0x0f, %ymm1, %ymm3
    vmulpd  %ymm7, %ymm3, %ymm11
    vmulpd  %ymm6, %ymm2, %ymm4
    vsubpd  %ymm11, %ymm4, %ymm4
    vmulpd  %ymm6, %ymm3, %ymm5
    vmulpd  %ymm7, %ymm2, %ymm11
    vaddpd  %ymm11, %ymm5, %ymm5
    vunpcklpd %ymm5, %ymm4, %ymm8
    vaddpd  %ymm8, %ymm0, %ymm9
    vsubpd  %ymm8, %ymm0, %ymm10
    vmovupd %ymm9, (%r9)
    vmovupd %ymm10, (%r10)
    add     $32, %r9
    add     $32, %r10
    add     %r12, %r11
    cmp     %r8, %r9
    jb      .LjS
    add     %r14, %rbx
    cmp     %rbp, %rbx
    jb      .LbS
    /* fall through */

.Ladv:                                    /* next stage: m <<= 1, ws >>= 1 */
    cmp     %rbp, %r14                   /* r14 = 2m; last stage had  */
    je      .Ldone                       /* m == n <=> 2m == 2n       */
    shl     $1, %r13
    shl     $1, %r14
    shr     $1, %r15
    shr     $1, %r12
    jmp     .Lstage

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

/* n == 1: plain copy, no twiddles, no butterflies */
.Ln1:
    vmovsd  (%rdx), %xmm0
    vmovsd  8(%rdx), %xmm1
    vmovsd  %xmm0, (%rcx)
    vmovsd  %xmm1, 8(%rcx)
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   fft, .-fft
    .section .note.GNU-stack,"",@progbits
