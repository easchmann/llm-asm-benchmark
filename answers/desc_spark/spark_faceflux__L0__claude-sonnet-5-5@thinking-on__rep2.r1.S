    .text
    .globl spark_faceflux
    .type spark_faceflux, @function

# ---------------------------------------------------------------
# flattening: rdi = pointer to cell i; returns xmm0
# ---------------------------------------------------------------
.Lflat:
    movsd   k_one(%rip), %xmm7
    lea     -56(%rdi), %rsi
    mov     $3, %ecx
1:
    movsd   88(%rsi), %xmm0
    subsd   -24(%rsi), %xmm0
    movsd   144(%rsi), %xmm1
    subsd   -80(%rsi), %xmm1
    andpd   absmask(%rip), %xmm0
    andpd   absmask(%rip), %xmm1
    movsd   k_1e99(%rip), %xmm2
    maxsd   %xmm2, %xmm1
    movapd  %xmm0, %xmm3
    divsd   %xmm1, %xmm3
    movsd   40(%rsi), %xmm4
    mulsd   32(%rsi), %xmm4
    divsd   %xmm4, %xmm0
    movsd   k_085(%rip), %xmm5
    movsd   k_085(%rip), %xmm6
    subsd   %xmm3, %xmm5
    subsd   k_075(%rip), %xmm6
    divsd   %xmm6, %xmm5
    minsd   k_one(%rip), %xmm5
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm5
    movsd   64(%rsi), %xmm2
    comisd  -48(%rsi), %xmm2
    jb      2f
    movsd   k_one(%rip), %xmm5
    jmp     3f
2:
    movsd   k_075(%rip), %xmm2
    subsd   %xmm0, %xmm2
    movsd   k_075(%rip), %xmm4
    subsd   k_025(%rip), %xmm4
    divsd   %xmm4, %xmm2
    minsd   k_one(%rip), %xmm2
    maxsd   %xmm2, %xmm5
3:
    minsd   %xmm5, %xmm7
    add     $56, %rsi
    dec     %ecx
    jnz     1b
    movapd  %xmm7, %xmm0
    ret

# ---------------------------------------------------------------
# reconstruct: rdi = cell ptr, xmm0 = f, xmm1 = smalldens,
# xmm2 = smallpres, rsi = qm out, rdx = qp out
# ---------------------------------------------------------------
.macro STEN dst, tmp, ca, sa, cb, sb, cc, sc
    movsd   \ca(%rip), \dst
    mulsd   \sa, \dst
    movsd   \cb(%rip), \tmp
    mulsd   \sb, \tmp
    addsd   \tmp, \dst
    movsd   \cc(%rip), \tmp
    mulsd   \sc, \tmp
    addsd   \tmp, \dst
.endm

.macro WEIGHTS c1, c2, c3
    movsd   \c1(%rip), %xmm3
    mulsd   %xmm13, %xmm3
    movsd   \c2(%rip), %xmm4
    mulsd   %xmm15, %xmm4
    movsd   \c3(%rip), %xmm5
    mulsd   %xmm6, %xmm5
    movapd  %xmm3, %xmm7
    addsd   %xmm4, %xmm7
    addsd   %xmm5, %xmm7
    movsd   k_one(%rip), %xmm14
    divsd   %xmm7, %xmm14
    mulsd   %xmm14, %xmm3
    mulsd   %xmm14, %xmm4
    mulsd   %xmm14, %xmm5
.endm

.macro BLEND
    mulsd   %xmm0, %xmm7
    movsd   k_one(%rip), %xmm3
    subsd   %xmm0, %xmm3
    mulsd   %xmm10, %xmm3
    addsd   %xmm3, %xmm7
.endm

.macro SQ4
    mulsd   %xmm4, %xmm4
    mulsd   k_1312(%rip), %xmm4
    mulsd   %xmm5, %xmm5
    mulsd   k_025(%rip), %xmm5
    addsd   %xmm5, %xmm4
.endm

.macro TAUFIX src
    movapd  %xmm14, %xmm4
    movapd  \src, %xmm5
    addsd   k_1e36(%rip), %xmm5
    divsd   %xmm5, %xmm4
    addsd   k_one(%rip), %xmm4
    movapd  %xmm4, \src
.endm

.Lrecon:
    xor     %r8d, %r8d
1:
    movsd   -112(%rdi,%r8), %xmm8
    movsd   -56(%rdi,%r8), %xmm9
    movsd   (%rdi,%r8), %xmm10
    movsd   56(%rdi,%r8), %xmm11
    movsd   112(%rdi,%r8), %xmm12
    # b1
    movsd   k_2(%rip), %xmm3
    mulsd   %xmm9, %xmm3
    movapd  %xmm8, %xmm4
    subsd   %xmm3, %xmm4
    addsd   %xmm10, %xmm4
    movsd   k_4(%rip), %xmm3
    mulsd   %xmm9, %xmm3
    movapd  %xmm8, %xmm5
    subsd   %xmm3, %xmm5
    movsd   k_3(%rip), %xmm3
    mulsd   %xmm10, %xmm3
    addsd   %xmm3, %xmm5
    SQ4
    movapd  %xmm4, %xmm13
    # b2
    movsd   k_2(%rip), %xmm3
    mulsd   %xmm10, %xmm3
    movapd  %xmm9, %xmm4
    subsd   %xmm3, %xmm4
    addsd   %xmm11, %xmm4
    movapd  %xmm9, %xmm5
    subsd   %xmm11, %xmm5
    SQ4
    movapd  %xmm4, %xmm15
    # b3
    movsd   k_2(%rip), %xmm3
    mulsd   %xmm11, %xmm3
    movapd  %xmm10, %xmm4
    subsd   %xmm3, %xmm4
    addsd   %xmm12, %xmm4
    movsd   k_3(%rip), %xmm5
    mulsd   %xmm10, %xmm5
    movsd   k_4(%rip), %xmm3
    mulsd   %xmm11, %xmm3
    subsd   %xmm3, %xmm5
    addsd   %xmm12, %xmm5
    SQ4
    movapd  %xmm4, %xmm6
    # tau
    movapd  %xmm13, %xmm14
    subsd   %xmm6, %xmm14
    andpd   absmask(%rip), %xmm14
    TAUFIX  %xmm13
    TAUFIX  %xmm15
    TAUFIX  %xmm6
    # up
    WEIGHTS k_01, k_06, k_03
    STEN    %xmm7, %xmm14, k_1_3, %xmm8, k_7_6n, %xmm9, k_11_6, %xmm10
    mulsd   %xmm3, %xmm7
    STEN    %xmm3, %xmm14, k_1_6n, %xmm9, k_5_6, %xmm10, k_1_3, %xmm11
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm7
    STEN    %xmm4, %xmm14, k_1_3, %xmm10, k_5_6, %xmm11, k_1_6n, %xmm12
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm7
    BLEND
    movsd   %xmm7, (%rdx,%r8)
    # um
    WEIGHTS k_03, k_06, k_01
    STEN    %xmm7, %xmm14, k_1_6n, %xmm8, k_5_6, %xmm9, k_1_3, %xmm10
    mulsd   %xmm3, %xmm7
    STEN    %xmm3, %xmm14, k_1_3, %xmm9, k_5_6, %xmm10, k_1_6n, %xmm11
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm7
    STEN    %xmm4, %xmm14, k_11_6, %xmm10, k_7_6n, %xmm11, k_1_3, %xmm12
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm7
    BLEND
    # monotonicity check
    movsd   (%rdx,%r8), %xmm3
    subsd   %xmm10, %xmm3
    movapd  %xmm10, %xmm4
    subsd   %xmm7, %xmm4
    mulsd   %xmm4, %xmm3
    xorpd   %xmm4, %xmm4
    comisd  %xmm4, %xmm3
    ja      2f
    movsd   %xmm10, (%rdx,%r8)
    movsd   %xmm10, (%rsi,%r8)
    jmp     3f
2:
    movsd   %xmm7, (%rsi,%r8)
3:
    add     $8, %r8
    cmp     $56, %r8
    jne     1b
    # clamps
    movapd  %xmm1, %xmm3
    maxsd   (%rdx), %xmm3
    movsd   %xmm3, (%rdx)
    movapd  %xmm2, %xmm3
    maxsd   32(%rdx), %xmm3
    movsd   %xmm3, 32(%rdx)
    movapd  %xmm1, %xmm3
    maxsd   (%rsi), %xmm3
    movsd   %xmm3, (%rsi)
    movapd  %xmm2, %xmm3
    maxsd   32(%rsi), %xmm3
    movsd   %xmm3, 32(%rsi)
    ret

# ---------------------------------------------------------------
# riemann: rdi = L, rsi = R, edx = hll, rcx = F, xmm0 = tiny
# ---------------------------------------------------------------
.macro CHKTINY ptr, off
    movsd   \off(\ptr), %xmm1
    comisd  %xmm0, %xmm1
    jae     .Lck\@
    xorpd   %xmm2, %xmm2
    comisd  %xmm2, %xmm1
    ja      .Lrz
.Lck\@:
.endm

.macro STATE PP, rr, uu, pp, UU, FF
    movsd   8(\PP), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   16(\PP), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   24(\PP), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   k_half(%rip), %xmm2
    mulsd   \rr, %xmm2
    mulsd   %xmm1, %xmm2
    addsd   48(\PP), %xmm2
    movsd   \rr, (\UU+0)(%rsp)
    movapd  \rr, %xmm3
    mulsd   8(\PP), %xmm3
    movsd   %xmm3, (\UU+8)(%rsp)
    movapd  \rr, %xmm3
    mulsd   16(\PP), %xmm3
    movsd   %xmm3, (\UU+16)(%rsp)
    movapd  \rr, %xmm3
    mulsd   24(\PP), %xmm3
    movsd   %xmm3, (\UU+24)(%rsp)
    movsd   %xmm2, (\UU+32)(%rsp)
    movapd  \rr, %xmm3
    mulsd   \uu, %xmm3
    movsd   %xmm3, (\FF+0)(%rsp)
    movapd  %xmm3, %xmm4
    mulsd   \uu, %xmm4
    addsd   \pp, %xmm4
    movsd   %xmm4, (\FF+8)(%rsp)
    movapd  %xmm3, %xmm4
    mulsd   16(\PP), %xmm4
    movsd   %xmm4, (\FF+16)(%rsp)
    mulsd   24(\PP), %xmm3
    movsd   %xmm3, (\FF+24)(%rsp)
    addsd   \pp, %xmm2
    mulsd   \uu, %xmm2
    movsd   %xmm2, (\FF+32)(%rsp)
.endm

.macro COPYF off
    xor     %eax, %eax
.Lcp\@:
    movsd   \off(%rsp,%rax), %xmm0
    movsd   %xmm0, (%rcx,%rax)
    add     $8, %rax
    cmp     $40, %rax
    jne     .Lcp\@
.endm

.Lriem:
    sub     $208, %rsp
    mov     %edx, %r10d
    CHKTINY %rdi, 0
    CHKTINY %rdi, 32
    CHKTINY %rsi, 0
    CHKTINY %rsi, 32
    movsd   (%rdi), %xmm8
    movsd   8(%rdi), %xmm9
    movsd   32(%rdi), %xmm10
    movsd   (%rsi), %xmm11
    movsd   8(%rsi), %xmm12
    movsd   32(%rsi), %xmm13
    movsd   40(%rdi), %xmm1
    mulsd   %xmm10, %xmm1
    divsd   %xmm8, %xmm1
    sqrtsd  %xmm1, %xmm1
    movsd   40(%rsi), %xmm2
    mulsd   %xmm13, %xmm2
    divsd   %xmm11, %xmm2
    sqrtsd  %xmm2, %xmm2
    movapd  %xmm9, %xmm14
    subsd   %xmm1, %xmm14
    movapd  %xmm12, %xmm3
    subsd   %xmm2, %xmm3
    minsd   %xmm3, %xmm14
    movapd  %xmm9, %xmm15
    addsd   %xmm1, %xmm15
    movapd  %xmm12, %xmm3
    addsd   %xmm2, %xmm3
    maxsd   %xmm3, %xmm15
    STATE   %rdi, %xmm8, %xmm9, %xmm10, 0, 80
    STATE   %rsi, %xmm11, %xmm12, %xmm13, 40, 120
    test    %r10d, %r10d
    jz      .Lnohll
    xorpd   %xmm0, %xmm0
    comisd  %xmm0, %xmm14
    jbe     .Lh1
    COPYF   80
    jmp     .Lrexit
.Lh1:
    comisd  %xmm15, %xmm0
    jbe     .Lh2
    COPYF   120
    jmp     .Lrexit
.Lh2:
    movapd  %xmm15, %xmm5
    subsd   %xmm14, %xmm5
    movapd  %xmm15, %xmm6
    mulsd   %xmm14, %xmm6
    xor     %eax, %eax
3:
    movsd   80(%rsp,%rax), %xmm0
    mulsd   %xmm15, %xmm0
    movsd   120(%rsp,%rax), %xmm1
    mulsd   %xmm14, %xmm1
    subsd   %xmm1, %xmm0
    movsd   40(%rsp,%rax), %xmm1
    subsd   (%rsp,%rax), %xmm1
    mulsd   %xmm6, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm5, %xmm0
    movsd   %xmm0, (%rcx,%rax)
    add     $8, %rax
    cmp     $40, %rax
    jne     3b
    jmp     .Lrexit

.Lnohll:
    xorpd   %xmm0, %xmm0
    comisd  %xmm0, %xmm14
    jb      .Ln1
    COPYF   80
    jmp     .Lrexit
.Ln1:
    movapd  %xmm14, %xmm0
    subsd   %xmm9, %xmm0            # nL
    movapd  %xmm15, %xmm1
    subsd   %xmm12, %xmm1           # nR
    movapd  %xmm11, %xmm2
    mulsd   %xmm12, %xmm2
    mulsd   %xmm1, %xmm2
    movapd  %xmm8, %xmm3
    mulsd   %xmm9, %xmm3
    mulsd   %xmm0, %xmm3
    subsd   %xmm3, %xmm2
    addsd   %xmm10, %xmm2
    subsd   %xmm13, %xmm2
    movapd  %xmm11, %xmm3
    mulsd   %xmm1, %xmm3
    movapd  %xmm8, %xmm4
    mulsd   %xmm0, %xmm4
    subsd   %xmm4, %xmm3
    divsd   %xmm3, %xmm2            # qs
    movapd  %xmm14, %xmm3
    subsd   %xmm2, %xmm3            # dL
    movapd  %xmm15, %xmm4
    subsd   %xmm2, %xmm4            # dR
    movapd  %xmm8, %xmm5
    mulsd   %xmm0, %xmm5
    movapd  %xmm2, %xmm6
    subsd   %xmm9, %xmm6
    mulsd   %xmm6, %xmm5
    addsd   %xmm10, %xmm5           # ps
    xorpd   %xmm6, %xmm6
    comisd  %xmm6, %xmm2
    jb      .Lcaseb
    # case A
    movsd   0(%rsp), %xmm6
    mulsd   %xmm0, %xmm6
    divsd   %xmm3, %xmm6
    movsd   %xmm6, 160(%rsp)
    mulsd   %xmm2, %xmm6
    movsd   %xmm6, 168(%rsp)
    movsd   16(%rsp), %xmm6
    mulsd   %xmm0, %xmm6
    divsd   %xmm3, %xmm6
    movsd   %xmm6, 176(%rsp)
    movsd   24(%rsp), %xmm6
    mulsd   %xmm0, %xmm6
    divsd   %xmm3, %xmm6
    movsd   %xmm6, 184(%rsp)
    movsd   32(%rsp), %xmm6
    mulsd   %xmm0, %xmm6
    divsd   %xmm3, %xmm6
    movapd  %xmm5, %xmm7
    mulsd   %xmm2, %xmm7
    movapd  %xmm10, %xmm1
    mulsd   %xmm9, %xmm1
    subsd   %xmm1, %xmm7
    divsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, 192(%rsp)
    movapd  %xmm14, %xmm0
    lea     0(%rsp), %r8
    lea     80(%rsp), %r9
    jmp     .Lfinal
.Lcaseb:
    xorpd   %xmm6, %xmm6
    comisd  %xmm6, %xmm15
    jb      .Lcasec
    movsd   40(%rsp), %xmm6
    mulsd   %xmm1, %xmm6
    divsd   %xmm4, %xmm6
    movsd   %xmm6, 160(%rsp)
    mulsd   %xmm2, %xmm6
    movsd   %xmm6, 168(%rsp)
    movsd   56(%rsp), %xmm6
    mulsd   %xmm1, %xmm6
    divsd   %xmm4, %xmm6
    movsd   %xmm6, 176(%rsp)
    movsd   64(%rsp), %xmm6
    mulsd   %xmm1, %xmm6
    divsd   %xmm4, %xmm6
    movsd   %xmm6, 184(%rsp)
    movsd   72(%rsp), %xmm6
    mulsd   %xmm1, %xmm6
    divsd   %xmm4, %xmm6
    movapd  %xmm5, %xmm7
    mulsd   %xmm2, %xmm7
    movapd  %xmm13, %xmm0
    mulsd   %xmm12, %xmm0
    subsd   %xmm0, %xmm7
    divsd   %xmm4, %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, 192(%rsp)
    movapd  %xmm15, %xmm0
    lea     40(%rsp), %r8
    lea     120(%rsp), %r9
.Lfinal:
    xor     %eax, %eax
1:
    movsd   160(%rsp,%rax), %xmm1
    subsd   (%r8,%rax), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   (%r9,%rax), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rcx,%rax)
    add     $8, %rax
    cmp     $40, %rax
    jne     1b
    jmp     .Lrexit
.Lcasec:
    COPYF   120
.Lrexit:
    add     $208, %rsp
    ret
.Lrz:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rcx)
    movsd   %xmm0, 8(%rcx)
    movsd   %xmm0, 16(%rcx)
    movsd   %xmm0, 24(%rcx)
    movsd   %xmm0, 32(%rcx)
    jmp     .Lrexit

# ---------------------------------------------------------------
.macro VISC o
    movsd   (%rdx), %xmm2
    mulsd   \o(%rdx), %xmm2
    movsd   (%rax), %xmm3
    mulsd   \o(%rax), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm0, %xmm2
    addsd   \o(%rcx), %xmm2
    movsd   %xmm2, \o(%rcx)
.endm

.macro EN PP, dst
    movsd   (\PP), \dst
    mulsd   k_half(%rip), \dst
    movsd   8(\PP), %xmm2
    mulsd   %xmm2, %xmm2
    movsd   16(\PP), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    movsd   24(\PP), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    mulsd   %xmm2, \dst
    addsd   48(\PP), \dst
.endm

spark_faceflux:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $200, %rsp
    movsd   %xmm0, 168(%rsp)
    movsd   %xmm1, 176(%rsp)
    movsd   %xmm2, 184(%rsp)
    movsd   %xmm3, 192(%rsp)
    mov     %rdi, %r13
    mov     %rsi, %r12
    mov     %rdx, %r14
    mov     %rcx, %rbp
    mov     %r8, %r15
    mov     $-1, %rbx
.Lloop:
    cmp     %r13, %rbx
    jg      .Ldone
    lea     4(%rbx), %rax
    imul    $56, %rax, %rdi
    add     %r12, %rdi
    call    .Lflat
    lea     4(%rbx), %rax
    imul    $56, %rax, %rdi
    add     %r12, %rdi
    movsd   176(%rsp), %xmm1
    movsd   184(%rsp), %xmm2
    lea     56(%rsp), %rsi
    lea     112(%rsp), %rdx
    call    .Lrecon
    test    %rbx, %rbx
    js      .Lskip
    lea     0(%rsp), %rdi
    lea     56(%rsp), %rsi
    xor     %edx, %edx
    test    %rbp, %rbp
    jz      1f
    mov     (%r14,%rbx,8), %rax
    or      8(%r14,%rbx,8), %rax
    setnz   %dl
1:
    lea     (%rbx,%rbx,4), %rax
    lea     (%r15,%rax,8), %rcx
    movsd   168(%rsp), %xmm0
    call    .Lriem
    lea     (%rbx,%rbx,4), %rax
    lea     (%r15,%rax,8), %rcx
    lea     4(%rbx), %rax
    imul    $56, %rax, %rax
    add     %r12, %rax              # b
    lea     -56(%rax), %rdx         # a
    movsd   8(%rdx), %xmm0
    subsd   8(%rax), %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    mulsd   192(%rsp), %xmm0        # avisc
    EN      %rdx, %xmm1             # ea
    EN      %rax, %xmm4             # eb
    movsd   (%rdx), %xmm2
    subsd   (%rax), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   (%rcx), %xmm2
    movsd   %xmm2, (%rcx)
    VISC    8
    VISC    16
    VISC    24
    subsd   %xmm4, %xmm1
    mulsd   %xmm0, %xmm1
    addsd   32(%rcx), %xmm1
    movsd   %xmm1, 32(%rcx)
.Lskip:
    xor     %eax, %eax
1:
    movsd   112(%rsp,%rax), %xmm0
    movsd   %xmm0, (%rsp,%rax)
    add     $8, %rax
    cmp     $56, %rax
    jne     1b
    inc     %rbx
    jmp     .Lloop
.Ldone:
    add     $200, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size spark_faceflux, .-spark_faceflux

    .section .rodata
    .balign 16
absmask: .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .balign 8
k_one:   .double 1.0
k_half:  .double 0.5
k_2:     .double 2.0
k_3:     .double 3.0
k_4:     .double 4.0
k_025:   .double 0.25
k_075:   .double 0.75
k_085:   .double 0.85
k_1e99:  .double 1e-99
k_1e36:  .double 1e-36
k_01:    .double 0.1
k_06:    .double 0.6
k_03:    .double 0.3
k_1312:  .quad 0x3FF1555555555555
k_1_3:   .quad 0x3FD5555555555555
k_1_6n:  .quad 0xBFC5555555555555
k_5_6:   .quad 0x3FEAAAAAAAAAAAAB
k_7_6n:  .quad 0xBFF2AAAAAAAAAAAB
k_11_6:  .quad 0x3FFD555555555555

    .section .note.GNU-stack,"",@progbits
