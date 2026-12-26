/* spark_flattening: constant flattening detector, vectorized 4 cells at a
 * time (AVX, 4x double).  The strided q-layout is first unpacked into three
 * contiguous scratch arrays pex/uex/gex (index k <-> cell k-3) on the stack:
 *     pex[k] = pressure(cell k-3), uex[k] = u_x(cell k-3), gex[k] = gamma(cell k-3)
 * For cell i and j = i+t (t = -1,0,1), with base pointer rcx = &pex[8*i0]:
 *     p[j+s]  -> pex[i+t+s+3]  -> rcx + 8*(t+s+3)   ("X" = s+3)
 *     u[j+s]  -> uex[i+t+s+3]  -> rcx + r8 + 8*(t+s+3)
 *     g[j]    -> gex[i+t+3]    -> rcx + r9 + 8*(t+3)
 * with r8 = 8*(n+6), r9 = 16*(n+6), and displacements dK = 8*(t+K).      */

    .section .rodata
    .align 32
.Lone:   .double 1.0
.Lzero:  .double 0.0
.Leps:   .double 1e-99
.Lc085:  .double 0.85
.Lc075:  .double 0.75
.Ltwo:   .double 2.0
.Lct:    .quad   0x3fb9999999999998      /* (0.85 - 0.75) as a double */
.Labs:   .quad   0x7fffffffffffffff
         .quad   0x7fffffffffffffff
         .quad   0x7fffffffffffffff
         .quad   0x7fffffffffffffff

    .text
    .globl spark_flattening
    .type  spark_flattening, @function

/* ymm constant registers: 0=m  1=one  2=zero  3=abs  4=eps  5=0.85  6=0.75
 * 7=(0.85-0.75)  8=2.0 ; ymm10..ymm15 are temporaries.
 * GPRs: rbx=n  rcx=&pex[i0]  r8=8*(n+6)  r9=16*(n+6)  r13=&flat  r14/r15 counters */

    .macro VBLK d1,d2,d3,d4,d5
    vmovupd   \d4(%rcx), %ymm10            /* p[j+1] */
    vmovupd   \d2(%rcx), %ymm11            /* p[j-1] */
    vsubpd    %ymm11, %ymm10, %ymm10
    vandpd    %ymm3, %ymm10, %ymm10        /* d1 = |p[j+1]-p[j-1]| */
    vmovupd   \d5(%rcx), %ymm11            /* p[j+2] */
    vmovupd   \d1(%rcx), %ymm12            /* p[j-2] */
    vsubpd    %ymm12, %ymm11, %ymm11
    vandpd    %ymm3, %ymm11, %ymm11
    vmaxpd    %ymm4, %ymm11, %ymm11        /* max(d2, 1e-99) */
    vdivpd    %ymm11, %ymm10, %ymm12       /* beta */
    vsubpd    %ymm12, %ymm5, %ymm13        /* 0.85 - beta */
    vdivpd    %ymm7, %ymm13, %ymm13        /* / (0.85-0.75) */
    vmaxpd    %ymm2, %ymm13, %ymm13
    vminpd    %ymm1, %ymm13, %ymm13        /* f1 */
    vmovupd   \d3(%rcx), %ymm14            /* p[j] */
    vmovupd   \d3(%rcx,%r9), %ymm15        /* gamma[j] */
    vmulpd    %ymm15, %ymm14, %ymm14
    vdivpd    %ymm14, %ymm10, %ymm14       /* z = d1/(gamma[j]*p[j]) */
    vsubpd    %ymm14, %ymm6, %ymm14        /* 0.75 - z */
    vmulpd    %ymm8, %ymm14, %ymm14        /* / (0.75-0.25) */
    vmaxpd    %ymm2, %ymm14, %ymm14
    vminpd    %ymm1, %ymm14, %ymm14        /* f2 */
    vmaxpd    %ymm14, %ymm13, %ymm13       /* max(f1, f2) */
    vmovupd   \d4(%rcx,%r8), %ymm14        /* u[j+1] */
    vmovupd   \d2(%rcx,%r8), %ymm15        /* u[j-1] */
    vcmppd    $1, %ymm15, %ymm14, %ymm14   /* mask: u[j+1] < u[j-1] */
    vblendvpd %ymm14, %ymm1, %ymm13, %ymm13/* f = cond ? max(f1,f2) : 1 */
    vminpd    %ymm13, %ymm0, %ymm0         /* m = min(m, f) */
    .endm

    .macro SBLK d1,d2,d3,d4,d5
    movsd     \d4(%rcx), %xmm0
    subsd     \d2(%rcx), %xmm0
    andpd     .Labs(%rip), %xmm0           /* d1 */
    movsd     \d5(%rcx), %xmm1
    subsd     \d1(%rcx), %xmm1
    andpd     .Labs(%rip), %xmm1
    maxsd     .Leps(%rip), %xmm1
    movsd     %xmm0, %xmm2
    divsd     %xmm1, %xmm2                  /* beta */
    movsd     .Lc085(%rip), %xmm5
    subsd     %xmm2, %xmm5
    divsd     .Lct(%rip), %xmm5
    maxsd     .Lzero(%rip), %xmm5
    minsd     .Lone(%rip), %xmm5            /* f1 */
    movsd     \d3(%rcx), %xmm3              /* p[j] */
    mulsd     \d3(%rcx,%r9), %xmm3          /* * gamma[j] */
    divsd     %xmm3, %xmm0                  /* z */
    movsd     .Lc075(%rip), %xmm4
    subsd     %xmm0, %xmm4
    mulsd     .Ltwo(%rip), %xmm4
    maxsd     .Lzero(%rip), %xmm4
    minsd     .Lone(%rip), %xmm4            /* f2 */
    maxsd     %xmm4, %xmm5                  /* max(f1, f2) */
    movsd     \d4(%rcx,%r8), %xmm0          /* u[j+1] */
    movsd     \d2(%rcx,%r8), %xmm7          /* u[j-1] */
    cmpsd     $1, %xmm7, %xmm0              /* mask: u[j+1] < u[j-1] */
    andpd     %xmm0, %xmm5
    andnpd    .Lone(%rip), %xmm0
    orpd      %xmm0, %xmm5                  /* f */
    minsd     %xmm5, %xmm6                  /* m = min(m, f) */
    .endm

spark_flattening:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r13
    push   %r14
    push   %r15

    mov    %rdx, %r13                        /* flat */
    mov    %rdi, %rbx                        /* n */

    /* allocate stack buffer: 24*(n+6) bytes, rounded up to 16 */
    lea    6(%rdi), %rax                     /* n+6 cells */
    mov    %rax, %r8
    shl    $3, %r8                           /* r8 = 8*(n+6) : uex offset */
    lea    (%r8,%r8), %r9                    /* r9 = 16*(n+6): gex offset */
    lea    (%rax,%rax,2), %rcx
    shl    $3, %rcx                          /* 24*(n+6) */
    add    $15, %rcx
    and    $-16, %rcx
    sub    %rcx, %rsp

    /* load vector constants */
    vxorpd      %ymm2, %ymm2, %ymm2
    vbroadcastsd .Lone(%rip), %ymm1
    vmovupd     .Labs(%rip), %ymm3
    vbroadcastsd .Leps(%rip), %ymm4
    vbroadcastsd .Lc085(%rip), %ymm5
    vbroadcastsd .Lc075(%rip), %ymm6
    vbroadcastsd .Lct(%rip), %ymm7
    vbroadcastsd .Ltwo(%rip), %ymm8
    vmovapd     %ymm1, %ymm0

    /* unpack u, p, gamma of cells -3 .. n+2 into contiguous arrays */
    lea    8(%rsi), %rdi                     /* &q[1]: u_tx of cell -3 */
    mov    %rsp, %rax                        /* pex cursor */
    lea    (%rsp,%r8), %r10                  /* uex cursor */
    lea    (%rsp,%r9), %r11                  /* gex cursor */
    lea    6(%rbx), %rcx                     /* n+6 cells */
.Lextract:
    vmovsd (%rdi), %xmm0                     /* u */
    vmovsd 24(%rdi), %xmm1                   /* p */
    vmovsd 32(%rdi), %xmm2                   /* gamma */
    vmovsd %xmm1, (%rax)
    vmovsd %xmm0, (%r10)
    vmovsd %xmm2, (%r11)
    add    $8, %rax
    add    $8, %r10
    add    $8, %r11
    add    $56, %rdi
    dec    %rcx
    jnz    .Lextract

    mov    %rsp, %rcx                        /* rcx = &pex[i0] */
    mov    %rbx, %r14
    shr    $2, %r14                          /* number of 4-cell blocks */
    jz     .Ltail
.Lvloop:
    vmovapd %ymm1, %ymm0                    /* m = 1 */
    VBLK 0,8,16,24,32                       /* j = i-1 */
    VBLK 8,16,24,32,40                      /* j = i   */
    VBLK 16,24,32,40,48                     /* j = i+1 */
    vmovupd %ymm0, (%r13)
    add    $32, %r13
    add    $32, %rcx
    dec    %r14
    jnz    .Lvloop
.Ltail:
    mov    %rbx, %r15
    and    $3, %r15                          /* trailing cells */
    jz     .Ldone
.Lstloop:
    movsd  .Lone(%rip), %xmm6               /* m = 1 */
    SBLK 0,8,16,24,32                       /* j = i-1 */
    SBLK 8,16,24,32,40                      /* j = i   */
    SBLK 16,24,32,40,48                     /* j = i+1 */
    movsd  %xmm6, (%r13)
    add    $8, %r13
    add    $8, %rcx
    dec    %r15
    jnz    .Lstloop
.Ldone:
    lea    -32(%rbp), %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %rbx
    pop    %rbp
    ret
    .size spark_flattening, .-spark_flattening
