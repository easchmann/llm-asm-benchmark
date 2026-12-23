# mm3 — three chained matrix multiplies:
#   E (ni x nj) = A (ni x nk) * B (nk x nj)
#   F (nj x nl) = C (nj x nm) * D (nm x nl)
#   G (ni x nl) = E (ni x nj) * F (nj x nl)
# GNU assembler, AT&T syntax, System V AMD64 ABI. Uses AVX (no AVX-512).

    .text
    .globl  mm3
    .type   mm3, @function

# ---------------------------------------------------------------------------
# Macro: generic row-major matrix multiply  C (M x N) = A (M x K) * B (K x N)
#
# Entry requirements:
#   %rdi = M   %rsi = K   %rdx = N
#   %r8  = A (M x K)      %r9  = B (K x N)      %r10 = C (M x N)
#
# Register usage (caller-saved only, so callee-saved regs survive):
#   %rdi : i (row of A/C) counter          %r8  : pointer to current A row
#   %rsi : k counter                       %r9  : pointer to current C row
#   %rdx : N (constant, kept intact)       %r10 : pointer to current B row
#   %rcx : scratch counters                %r11 : B base pointer
#   %rax : byte offset of j within a row
#   %ymm0 accumulator, %ymm1 broadcast A[i][k], %ymm2 B[k][j..j+3]
#
# Loop order: i -> j (vector blocks of 4, then scalar tail) -> k
# The frame slots -56(%rbp) / -64(%rbp) are scratch stashes provided by mm3.
# ---------------------------------------------------------------------------
.macro MATMUL
    mov     %r9,  %r11              # r11 = B base
    mov     %r10, %r9               # r9  = C row pointer
    mov     %rsi, -56(%rbp)         # stash K
    mov     %rdx, %rax
    shr     $2,   %rax
    mov     %rax, -64(%rbp)         # stash V = N / 4 (number of 4-wide blocks)

.Lrow\@:                            # ---- for each row i ----
    xor     %eax, %eax              # rax = byte offset j = 0
    mov     -64(%rbp), %rcx         # vector block count
    test    %rcx, %rcx
    jz      .Ltail\@

.Ljvec\@:                           # ---- 4-wide j blocks ----
    vxorps  %ymm0, %ymm0, %ymm0     # accumulator = 0
    mov     %r11, %r10              # r10 = B row for k = 0
    mov     -56(%rbp), %rsi         # k counter = K
.Lkvec\@:
    vmovddup -8(%r8,%rsi,8), %ymm1  # broadcast A[i][k]  (rsi counts K..1)
    vmovupd (%r10,%rax), %ymm2      # B[k][j .. j+3]
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    lea     (%r10,%rdx,8), %r10     # next row of B
    dec     %rsi
    jnz     .Lkvec\@
    vmovupd %ymm0, (%r9,%rax)       # C[i][j .. j+3] = sum_k A[i][k]*B[k][j..]
    add     $32,  %rax
    dec     %rcx
    jnz     .Ljvec\@

.Ltail\@:                           # ---- scalar tail (N & 3 columns) ----
    mov     %rdx, %rcx
    and     $3,   %rcx
    jz      .Lnextrow\@
.Ljt\@:
    vxorps  %xmm0, %xmm0, %xmm0
    mov     %r11, %r10
    mov     -56(%rbp), %rsi
.Lkt\@:
    vmovsd  -8(%r8,%rsi,8), %xmm1   # A[i][k]
    vmulsd  (%r10,%rax), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    lea     (%r10,%rdx,8), %r10     # next row of B
    dec     %rsi
    jnz     .Lkt\@
    vmovsd  %xmm0, (%r9,%rax)       # C[i][j]
    add     $8,   %rax
    dec     %rcx
    jnz     .Ljt\@

.Lnextrow\@:
    mov     -56(%rbp), %rcx
    lea     (%r8,%rcx,8), %r8       # A row pointer += K * 8
    lea     (%r9,%rdx,8), %r9       # C row pointer += N * 8
    dec     %rdi
    jnz     .Lrow\@
.endm

# ---------------------------------------------------------------------------
mm3:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $40, %rsp               # locals: -48(%rbp) nm, -56 K stash, -64 V stash

    # register args: %rdi=ni %rsi=nj %rdx=nk %rcx=nl %r8=nm %r9=E
    # stack args:    16(%rbp)=A 24=B 32=F 40=C 48=D 56=G
    mov     %rdi, %r12              # keep ni
    mov     %rsi, %r13              # keep nj
    mov     %rcx, %r14              # keep nl
    mov     %r9,  %rbx              # keep E (needed again for the last multiply)
    mov     %r8,  -48(%rbp)         # keep nm
    mov     56(%rbp), %r15          # keep G

    # ---- E (ni x nj) = A (ni x nk) * B (nk x nj) ----
    mov     %r12, %rdi              # M = ni
    mov     %rdx, %rsi              # K = nk
    mov     %r13, %rdx              # N = nj
    mov     16(%rbp), %r8           # A
    mov     24(%rbp), %r9           # B
    mov     %rbx,  %r10             # C = E
    MATMUL

    # ---- F (nj x nl) = C (nj x nm) * D (nm x nl) ----
    mov     %r13, %rdi              # M = nj
    mov     -48(%rbp), %rsi         # K = nm
    mov     %r14, %rdx              # N = nl
    mov     40(%rbp), %r8           # C
    mov     48(%rbp), %r9           # D
    mov     32(%rbp), %r10          # C = F
    MATMUL

    # ---- G (ni x nl) = E (ni x nj) * F (nj x nl) ----
    mov     %r12, %rdi              # M = ni
    mov     %r13, %rsi              # K = nj
    mov     %r14, %rdx              # N = nl
    mov     %rbx,  %r8              # A = E
    mov     32(%rbp), %r9           # B = F
    mov     %r15, %r10              # C = G
    MATMUL

    vzeroupper
    add     $40, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
