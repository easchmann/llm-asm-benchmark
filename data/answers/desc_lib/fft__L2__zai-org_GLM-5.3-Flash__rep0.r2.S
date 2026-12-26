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

    The twiddle vectors wR/wI are built only from primitives whose
    semantics are unambiguous (vbroadcastsd, vunpcklpd, vpermilpd),
    avoiding vblendpd-style control-bit operand-order pitfalls.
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
   rbx = 2*j (doubles), r9 = 2*rev(j) (doubles), r10 = n.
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
     r13 = 16*h bytes          (length of a-part of a block)
     r14 = 2*m doubles         (block step)
     r15 = 16*ws bytes         (tw jump from twiddle of j to j+1)
     r12 = 32*ws bytes         (tw jump per iteration, j += 2)
     rbx = P (double index of block start), rbp = 2n end.
   Inner loop: 2 complexes per iteration (j and j+1).
   Both the strided (ws > 1) and the last stage (ws == 1) use the
   same code path: twiddles are gathered with broadcast loads,
   so ws == 1 simply means the "+r15" load is the adjacent complex. */
    cmp     $4, %rdi
    jb      .Ldone

    mov     %rdi, %r15
    shl     $2, %r15                     /* 16*(n/4)                */
    mov     %rdi, %r12
    shl     $3, %r12                     /* 32*(n/4)                */
    mov     $32, %r13d                   /* 16*h, h = m/2 = 2       */
    mov     $8,  %r14d                   /* 2*m, m = 4              */
    xor     %ebx, %ebx                   /* P = 0                   */

.Lstage:
.Lb:
    lea     (%rcx,%rbx,8), %r9           /* pa = y + 8*P            */
    lea     (%r9,%r13), %r8              /* end of a's              */
    mov     %r8, %r10                    /* pb (start of b's)       */
    xor     %r11d, %r11d                 /* wq: byte offset in tw   */
.Lj:
    lea     (%rsi,%r11), %rax            /* &tw[ws*j] (real part)   */

    /* wR = [wr_j, wr_j, wr_{j+1}, wr_{j+1}] */
    vbroadcastsd (%rax), %ymm4             /* all lanes = wr_j        */
    vbroadcastsd (%rax,%r15), %ymm5        /* all lanes = wr_{j+1}    */
    vunpcklpd %ymm5, %ymm4, %ymm4          /* [wrj,wr1,wrj,wr1]       */
    vpermilpd $0x0c, %ymm4, %ymm8          /* [wrj,wrj,wr1,wr1]       */

    /* wI = [wi_j, wi_j, wi_{j+1}, wi_{j+1}] */
    vbroadcastsd 8(%rax), %ymm4            /* all lanes = wi_j        */
    vbroadcastsd 8(%rax,%r15), %ymm5       /* all lanes = wi_{j+1}    */
    vunpcklpd %ymm5, %ymm4, %ymm4          /* [wij,wi1,wij,wi1]       */
    vpermilpd $0x0c, %ymm4, %ymm9          /* [wij,wij,wi1,wi1]       */

    vmovupd (%r9), %ymm0                   /* a (2 complexes)         */
    vmovupd (%r10), %ymm1                  /* b                       */
    vmovddup %ymm1, %ymm2                  /* bR = [br0,br0,br1,br1]  */
    vpermilpd $0x0f, %ymm1, %ymm3          /* bI = [bi0,bi0,bi1,bi1]  */

    vmulpd  %ymm9, %ymm3, %ymm10           /* bI*wI                   */
    vmulpd  %ymm8, %ymm2, %ymm11           /* bR*wR                   */
    vsubpd  %ymm10, %ymm11, %ymm11         /* real(t)                 */
    vmulpd  %ymm8, %ymm3, %ymm12           /* bI*wR                   */
    vmulpd  %ymm9, %ymm2, %ymm13           /* bR*wI                   */
    vaddpd  %ymm13, %ymm12, %ymm12         /* imag(t)                 */
    vunpcklpd %ymm12, %ymm11, %ymm14       /* t = [re,im] interleaved */
    vaddpd  %ymm14, %ymm0, %ymm15          /* a + t                   */
    vsubpd  %ymm14, %ymm0, %ymm10          /* a - t                   */
    vmovupd %ymm15, (%r9)
    vmovupd %ymm10, (%r10)
    add     $32, %r9
    add     $32, %r10
    add     %r12, %r11
    cmp     %r8, %r9
    jb      .Lj
    add     %r14, %rbx
    cmp     %rbp, %rbx
    jb      .Lb

.Ladv:                                    /* next stage: m <<= 1, ws >>= 1 */
    cmp     %rbp, %r14                   /* r14 = 2m; last stage     */
    je      .Ldone                       /* had m == n <=> 2m == 2n  */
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
