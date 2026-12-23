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
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Register assignment:
    #   %rbx = ni   %rbp = nj   %r12 = nk   %r13 = nl   %r14 = nm   %r15 = E
    # Stack arguments, offsets relative to %rsp after the 6 pushes
    # (entry: [rsp]=ret, [rsp+8]=A, ...; pushes shift everything by 48):
    #   56(%rsp) = A   64(%rsp) = B   72(%rsp) = F
    #   80(%rsp) = C   88(%rsp) = D   96(%rsp) = G
    mov     %rdi, %rbx              # ni
    mov     %rsi, %rbp              # nj
    mov     %rdx, %r12              # nk
    mov     %rcx, %r13              # nl
    mov     %r8,  %r14              # nm
    mov     %r9,  %r15              # E

# ============================================================
# Pass 1:  E = A * B      (W = nj output columns, K = nk reduction)
# ============================================================

    # ---- Zero E (ni*nj elements) ----
    vxorpd  %ymm0, %ymm0, %ymm0
    mov     %rbx, %rax
    imul    %rbp, %rax              # rax = ni*nj
    mov     %rax, %rcx
    shr     $2, %rcx                # vector store count = N >> 2
    mov     %r15, %rsi              # pointer into E
    jrcxz   .Lz1s
.Lz1v:
    vmovupd %ymm0, (%rsi)
    add     $32, %rsi
    dec     %rcx
    jnz     .Lz1v
.Lz1s:
    and     $3, %rax                # remainder = N & 3
    jz      .Lz1d
.Lz1sc:
    vmovsd  %xmm0, (%rsi)
    add     $8, %rsi
    dec     %rax
    jnz     .Lz1sc
.Lz1d:

    mov     %rbp, %rdx
    and     $3, %rdx                # rdx = nj & 3 (scalar tail count)
    mov     56(%rsp), %rsi          # rsi = current row of A
    mov     %r15, %rdi              # rdi = current row of E
    xor     %r10d, %r10d            # i = 0
.Lp1_i:
    mov     64(%rsp), %r11          # r11 = B (current row of B, reset per i)
    xor     %ecx, %ecx              # k = 0
.Lp1_k:
    vbroadcastsd (%rsi,%rcx,8), %ymm0   # a = A[i*nk + k]
    mov     %r11, %r8               # r8 -> row of B
    mov     %rdi, %r9               # r9 -> row of E
    mov     %rbp, %rax
    shr     $2, %rax                # vector trips = nj >> 2
    jz      .Lp1_t                  # nj < 4: skip vector part, do scalar tail
.Lp1_v:
    vmulpd  (%r8), %ymm0, %ymm1     # a * B[k*nj + j .. +3]
    vaddpd  (%r9), %ymm1, %ymm1     # += E[i*nj + j .. +3]
    vmovupd %ymm1, (%r9)
    add     $32, %r8
    add     $32, %r9
    dec     %rax
    jnz     .Lp1_v
.Lp1_t:
    mov     %rdx, %rax              # scalar tail: nj & 3 elements
    test    %rax, %rax
    jz      .Lp1_d
.Lp1_s:
    vmulsd  (%r8), %xmm0, %xmm1
    vaddsd  (%r9), %xmm1, %xmm1
    vmovsd  %xmm1, (%r9)
    add     $8, %r8
    add     $8, %r9
    dec     %rax
    jnz     .Lp1_s
.Lp1_d:
    lea     (%r11,%rbp,8), %r11     # next row of B: += nj*8
    inc     %rcx
    cmp     %r12, %rcx
    jb      .Lp1_k
    lea     (%rsi,%r12,8), %rsi     # next row of A: += nk*8
    lea     (%rdi,%rbp,8), %rdi     # next row of E: += nj*8
    inc     %r10
    cmp     %rbx, %r10
    jb      .Lp1_i

# ============================================================
# Pass 2:  F = C * D      (W = nl output columns, K = nm reduction)
# ============================================================

    # ---- Zero F (nj*nl elements) ----
    vxorpd  %ymm0, %ymm0, %ymm0
    mov     %rbp, %rax
    imul    %r13, %rax              # rax = nj*nl
    mov     %rax, %rcx
    shr     $2, %rcx
    mov     72(%rsp), %rsi          # pointer into F
    jrcxz   .Lz2s
.Lz2v:
    vmovupd %ymm0, (%rsi)
    add     $32, %rsi
    dec     %rcx
    jnz     .Lz2v
.Lz2s:
    and     $3, %rax
    jz      .Lz2d
.Lz2sc:
    vmovsd  %xmm0, (%rsi)
    add     $8, %rsi
    dec     %rax
    jnz     .Lz2sc
.Lz2d:

    mov     %r13, %rdx
    and     $3, %rdx                # rdx = nl & 3
    mov     80(%rsp), %rsi          # rsi = current row of C
    mov     72(%rsp), %rdi          # rdi = current row of F
    xor     %r10d, %r10d            # j = 0
.Lp2_j:
    mov     88(%rsp), %r11          # r11 = D (current row of D, reset per j)
    xor     %ecx, %ecx              # m = 0
.Lp2_m:
    vbroadcastsd (%rsi,%rcx,8), %ymm0   # c = C[j*nm + m]
    mov     %r11, %r8               # r8 -> row of D
    mov     %rdi, %r9               # r9 -> row of F
    mov     %r13, %rax
    shr     $2, %rax                # vector trips = nl >> 2
    jz      .Lp2_t                  # nl < 4: skip vector part, do scalar tail
.Lp2_v:
    vmulpd  (%r8), %ymm0, %ymm1
    vaddpd  (%r9), %ymm1, %ymm1
    vmovupd %ymm1, (%r9)
    add     $32, %r8
    add     $32, %r9
    dec     %rax
    jnz     .Lp2_v
.Lp2_t:
    mov     %rdx, %rax              # scalar tail: nl & 3 elements
    test    %rax, %rax
    jz      .Lp2_d
.Lp2_s:
    vmulsd  (%r8), %xmm0, %xmm1
    vaddsd  (%r9), %xmm1, %xmm1
    vmovsd  %xmm1, (%r9)
    add     $8, %r8
    add     $8, %r9
    dec     %rax
    jnz     .Lp2_s
.Lp2_d:
    lea     (%r11,%r13,8), %r11     # next row of D: += nl*8
    inc     %rcx
    cmp     %r14, %rcx
    jb      .Lp2_m
    lea     (%rsi,%r14,8), %rsi     # next row of C: += nm*8
    lea     (%rdi,%r13,8), %rdi     # next row of F: += nl*8
    inc     %r10
    cmp     %rbp, %r10
    jb      .Lp2_j

# ============================================================
# Pass 3:  G = E * F      (W = nl output columns, K = nj reduction)
# ============================================================

    # ---- Zero G (ni*nl elements) ----
    vxorpd  %ymm0, %ymm0, %ymm0
    mov     %rbx, %rax
    imul    %r13, %rax              # rax = ni*nl
    mov     %rax, %rcx
    shr     $2, %rcx
    mov     96(%rsp), %rsi          # pointer into G
    jrcxz   .Lz3s
.Lz3v:
    vmovupd %ymm0, (%rsi)
    add     $32, %rsi
    dec     %rcx
    jnz     .Lz3v
.Lz3s:
    and     $3, %rax
    jz      .Lz3d
.Lz3sc:
    vmovsd  %xmm0, (%rsi)
    add     $8, %rsi
    dec     %rax
    jnz     .Lz3sc
.Lz3d:

    mov     %r13, %rdx
    and     $3, %rdx                # rdx = nl & 3
    mov     %r15, %rsi              # rsi = current row of E
    mov     96(%rsp), %rdi          # rdi = current row of G
    xor     %r10d, %r10d            # i = 0
.Lp3_i:
    mov     72(%rsp), %r11          # r11 = F (current row of F, reset per i)
    xor     %ecx, %ecx              # m = 0 (reduction index over nj)
.Lp3_m:
    vbroadcastsd (%rsi,%rcx,8), %ymm0   # e = E[i*nj + m]
    mov     %r11, %r8               # r8 -> row of F
    mov     %rdi, %r9               # r9 -> row of G
    mov     %r13, %rax
    shr     $2, %rax                # vector trips = nl >> 2
    jz      .Lp3_t                  # nl < 4: skip vector part, do scalar tail
.Lp3_v:
    vmulpd  (%r8), %ymm0, %ymm1
    vaddpd  (%r9), %ymm1, %ymm1
    vmovupd %ymm1, (%r9)
    add     $32, %r8
    add     $32, %r9
    dec     %rax
    jnz     .Lp3_v
.Lp3_t:
    mov     %rdx, %rax              # scalar tail: nl & 3 elements
    test    %rax, %rax
    jz      .Lp3_d
.Lp3_s:
    vmulsd  (%r8), %xmm0, %xmm1
    vaddsd  (%r9), %xmm1, %xmm1
    vmovsd  %xmm1, (%r9)
    add     $8, %r8
    add     $8, %r9
    dec     %rax
    jnz     .Lp3_s
.Lp3_d:
    lea     (%r11,%r13,8), %r11     # next row of F: += nl*8
    inc     %rcx
    cmp     %rbp, %rcx
    jb      .Lp3_m
    lea     (%rsi,%rbp,8), %rsi     # next row of E: += nj*8
    lea     (%rdi,%r13,8), %rdi     # next row of G: += nl*8
    inc     %r10
    cmp     %rbx, %r10
    jb      .Lp3_i

# ============================================================

    xor     %eax, %eax              # void return
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size mm3, .-mm3
