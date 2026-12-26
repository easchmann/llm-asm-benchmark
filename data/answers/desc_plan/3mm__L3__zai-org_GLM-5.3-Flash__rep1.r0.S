# mm3 - void mm3(long ni, long nj, long nk, long nl, long nm,
#                 double *E, const double *A, const double *B,
#                 double *F, const double *C, const double *D, double *G)
#
# Computes E = A*B (ni x nk times nk x nj),
#          F = C*D (nj x nm times nm x nl),
#          G = E*F (ni x nj times nj x nl -> ni x nl).
# E and F are scratch (zeroed then accumulated into), G is pure output.
#
# GNU assembler, AT&T syntax, System V x86-64, AVX (256-bit), no calls.

    .text
    .globl mm3
    .type  mm3, @function
mm3:
    # Callee-saved registers used throughout.
    push    rbx
    push    rbp
    push    r12
    push    r13
    push    r14
    push    r15

    # Register assignment:
    #   rbx = ni   rbp = nj   r12 = nk   r13 = nl   r14 = nm   r15 = E
    # Stack arguments, offsets relative to rsp after the 6 pushes:
    #   [rsp+56] = A   [rsp+64] = B   [rsp+72] = F
    #   [rsp+80] = C   [rsp+88] = D   [rsp+96] = G
    mov     rbx,  rdi               # ni
    mov     rbp,  rsi               # nj
    mov     r12,  rdx               # nk
    mov     r13,  rcx               # nl
    mov     r14,  r8                # nm
    mov     r15,  r9                # E

# ============================================================
# Pass 1:  E = A * B      (W = nj output columns, K = nk reduction)
# ============================================================

    # ---- Zero E (ni*nj elements) ----
    vxorpd  ymm0, ymm0, ymm0
    mov     rax,  rbx
    imul    rax,  rbp               # rax = ni*nj
    mov     rcx,  rax
    shr     rcx,  2                 # vector store count = N >> 2
    mov     rsi,  r15               # pointer into E
    jrcxz   .Lz1s
.Lz1v:
    vmovupd [rsi], ymm0
    add     rsi,  32
    dec     rcx
    jnz     .Lz1v
.Lz1s:
    and     rax,  3                 # remainder = N & 3
    jz      .Lz1d
.Lz1sc:
    vmovsd  [rsi], xmm0
    add     rsi,  8
    dec     rax
    jnz     .Lz1sc
.Lz1d:

    mov     rdx,  rbp
    and     rdx,  3                 # rdx = nj & 3 (scalar tail count, per pass)
    mov     rsi,  [rsp+56]          # rsi = current row of A
    mov     rdi,  r15               # rdi = current row of E
    xor     r10d, r10d              # i = 0
.Lp1_i:
    mov     r11,  [rsp+64]          # r11 = B (current row of B, reset per i)
    xor     ecx,  ecx               # k = 0
.Lp1_k:
    vbroadcastsd ymm0, [rsi + rcx*8]  # a = A[i*nk + k]
    mov     r8,   r11               # r8 -> row of B
    mov     r9,   rdi               # r9 -> row of E
    mov     rax,  rbp
    shr     rax,  2                 # vector trips = nj >> 2
.Lp1_v:
    vmulpd  ymm1, ymm0, [r8]        # a * B[k*nj + j .. +3]
    vaddpd  ymm1, ymm1, [r9]        # += E[i*nj + j .. +3]
    vmovupd [r9], ymm1
    add     r8,   32
    add     r9,   32
    dec     rax
    jnz     .Lp1_v
    mov     rax,  rdx               # scalar tail: nj & 3 elements
    test    rax,  rax
    jz      .Lp1_t
.Lp1_s:
    vmulsd  xmm1, xmm0, [r8]
    vaddsd  xmm1, xmm1, [r9]
    vmovsd  [r9],  xmm1
    add     r8,   8
    add     r9,   8
    dec     rax
    jnz     .Lp1_s
.Lp1_t:
    lea     r11,  [r11 + rbp*8]     # next row of B: += nj*8
    inc     rcx
    cmp     rcx,  r12
    jb      .Lp1_k
    lea     rsi,  [rsi + r12*8]     # next row of A: += nk*8
    lea     rdi,  [rdi + rbp*8]     # next row of E: += nj*8
    inc     r10
    cmp     r10,  rbx
    jb      .Lp1_i

# ============================================================
# Pass 2:  F = C * D      (W = nl output columns, K = nm reduction)
# ============================================================

    # ---- Zero F (nj*nl elements) ----
    vxorpd  ymm0, ymm0, ymm0
    mov     rax,  rbp
    imul    rax,  r13               # rax = nj*nl
    mov     rcx,  rax
    shr     rcx,  2
    mov     rsi,  [rsp+72]          # pointer into F
    jrcxz   .Lz2s
.Lz2v:
    vmovupd [rsi], ymm0
    add     rsi,  32
    dec     rcx
    jnz     .Lz2v
.Lz2s:
    and     rax,  3
    jz      .Lz2d
.Lz2sc:
    vmovsd  [rsi], xmm0
    add     rsi,  8
    dec     rax
    jnz     .Lz2sc
.Lz2d:

    mov     rdx,  r13
    and     rdx,  3                 # rdx = nl & 3
    mov     rsi,  [rsp+80]          # rsi = current row of C
    mov     rdi,  [rsp+72]          # rdi = current row of F
    xor     r10d, r10d              # j = 0
.Lp2_j:
    mov     r11,  [rsp+88]          # r11 = D (current row of D, reset per j)
    xor     ecx,  ecx               # m = 0
.Lp2_m:
    vbroadcastsd ymm0, [rsi + rcx*8]  # c = C[j*nm + m]
    mov     r8,   r11               # r8 -> row of D
    mov     r9,   rdi               # r9 -> row of F
    mov     rax,  r13
    shr     rax,  2                 # vector trips = nl >> 2
.Lp2_v:
    vmulpd  ymm1, ymm0, [r8]
    vaddpd  ymm1, ymm1, [r9]
    vmovupd [r9], ymm1
    add     r8,   32
    add     r9,   32
    dec     rax
    jnz     .Lp2_v
    mov     rax,  rdx               # scalar tail: nl & 3 elements
    test    rax,  rax
    jz      .Lp2_t
.Lp2_s:
    vmulsd  xmm1, xmm0, [r8]
    vaddsd  xmm1, xmm1, [r9]
    vmovsd  [r9],  xmm1
    add     r8,   8
    add     r9,   8
    dec     rax
    jnz     .Lp2_s
.Lp2_t:
    lea     r11,  [r11 + r13*8]     # next row of D: += nl*8
    inc     rcx
    cmp     rcx,  r14
    jb      .Lp2_m
    lea     rsi,  [rsi + r14*8]     # next row of C: += nm*8
    lea     rdi,  [rdi + r13*8]     # next row of F: += nl*8
    inc     r10
    cmp     r10,  rbp
    jb      .Lp2_j

# ============================================================
# Pass 3:  G = E * F      (W = nl output columns, K = nj reduction)
# ============================================================

    # ---- Zero G (ni*nl elements) ----
    vxorpd  ymm0, ymm0, ymm0
    mov     rax,  rbx
    imul    rax,  r13               # rax = ni*nl
    mov     rcx,  rax
    shr     rcx,  2
    mov     rsi,  [rsp+96]          # pointer into G
    jrcxz   .Lz3s
.Lz3v:
    vmovupd [rsi], ymm0
    add     rsi,  32
    dec     rcx
    jnz     .Lz3v
.Lz3s:
    and     rax,  3
    jz      .Lz3d
.Lz3sc:
    vmovsd  [rsi], xmm0
    add     rsi,  8
    dec     rax
    jnz     .Lz3sc
.Lz3d:

    mov     rdx,  r13
    and     rdx,  3                 # rdx = nl & 3
    mov     rsi,  r15               # rsi = current row of E
    mov     rdi,  [rsp+96]          # rdi = current row of G
    xor     r10d, r10d              # i = 0
.Lp3_i:
    mov     r11,  [rsp+72]          # r11 = F (current row of F, reset per i)
    xor     ecx,  ecx               # m = 0 (reduction index over nj)
.Lp3_m:
    vbroadcastsd ymm0, [rsi + rcx*8]  # e = E[i*nj + m]
    mov     r8,   r11               # r8 -> row of F
    mov     r9,   rdi               # r9 -> row of G
    mov     rax,  r13
    shr     rax,  2                 # vector trips = nl >> 2
.Lp3_v:
    vmulpd  ymm1, ymm0, [r8]
    vaddpd  ymm1, ymm1, [r9]
    vmovupd [r9], ymm1
    add     r8,   32
    add     r9,   32
    dec     rax
    jnz     .Lp3_v
    mov     rax,  rdx               # scalar tail: nl & 3 elements
    test    rax,  rax
    jz      .Lp3_t
.Lp3_s:
    vmulsd  xmm1, xmm0, [r8]
    vaddsd  xmm1, xmm1, [r9]
    vmovsd  [r9],  xmm1
    add     r8,   8
    add     r9,   8
    dec     rax
    jnz     .Lp3_s
.Lp3_t:
    lea     r11,  [r11 + r13*8]     # next row of F: += nl*8
    inc     rcx
    cmp     rcx,  rbp
    jb      .Lp3_m
    lea     rsi,  [rsi + rbp*8]     # next row of E: += nj*8
    lea     rdi,  [rdi + r13*8]     # next row of G: += nl*8
    inc     r10
    cmp     r10,  rbx
    jb      .Lp3_i

# ============================================================

    xor     eax,  eax               # void return
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbp
    pop     rbx
    ret
    .size mm3, .-mm3
