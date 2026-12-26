# mm3(long ni, long nj, long nk, long nl, long nm,
#     double *E, const double *A, const double *B,
#     double *F, const double *C, const double *D, double *G)
#
# Computes G = (A*B)*(C*D), using E (ni x nj) for AB and F (nj x nl) for CD.
# E, F may also be used as scratch. G is written from scratch.
#
# AT&T syntax, System V AMD64 ABI, GNU assembler.
# Uses AVX (no AVX-512), no external calls.
#
# Accumulation order per output element matches the naive triple loop
# (sequential over the reduction index), so results are bitwise identical
# to a straightforward C implementation.

    .text
    .globl mm3
    .type mm3,@function
mm3:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $64, %rsp                 # frame: [rsp, rsp+64); entry rsp = here +112

    # Save arguments we'll need later or that get clobbered.
    mov  %rdi, 32(%rsp)            # ni
    mov  %r8,  40(%rsp)            # nm
    mov  %r9,  48(%rsp)            # E base
    mov  %rcx, %r12                # nl (persists)
    mov  %rsi, %rbp                # nj (persists)

    # Stack-resident args (read-only): A=120(rsp) B=128 F=136 C=144 D=152 G=160

# ============================ Phase 1: E = A * B ============================
# E(i,j) += A(i,k) * B(k,j) accumulated over k in order, per element.
    mov  %rdx, %r14                # nk (k loop count; also nk doubles = A row stride)
    lea  (,%rsi,8), %r15           # nj*8 (E row stride, B row stride)
    mov  120(%rsp), %r10           # pA element pointer (A[i][k])
    mov  128(%rsp), %r11           # B base
    mov  %rdi, %r13                # i = ni

.L1i:
    # Zero E row (nj doubles)
    mov  %r9, %rax
    mov  %rbp, %rcx
    vpxor %xmm0, %xmm0, %xmm0
.L1z:
    vmovsd %xmm0, (%rax)
    add  $8, %rax
    dec  %rcx
    jnz  .L1z

    mov  %r11, %rsi                # pB row pointer (starts at row 0 for this i)
    mov  %r14, %rbx                # k = nk
.L1k:
    vmovddup (%r10), %ymm0         # broadcast A[i][k]
    mov  %r9, %rdx                 # pE element pointer (restart at row start)
    mov  %rsi, %rcx                # pB element pointer (row k of B)
    mov  %rbp, %rax
    shr  $2, %rax
    jz   .L1tp
.L1l:
    vmovupd (%rcx), %ymm1          # B[k][j .. j+3]
    vmulpd %ymm0, %ymm1, %ymm2
    vaddpd (%rdx), %ymm2, %ymm2
    vmovupd %ymm2, (%rdx)
    add  $32, %rcx
    add  $32, %rdx
    dec  %rax
    jnz  .L1l
.L1tp:
    mov  %rbp, %rax
    and  $3, %rax
    jz   .L1kn
.L1t:
    vmovsd (%rcx), %xmm1           # B[k][j]
    vmulpd %xmm0, %xmm1, %xmm1
    vaddsd (%rdx), %xmm1, %xmm1
    vmovsd %xmm1, (%rdx)
    add  $8, %rcx
    add  $8, %rdx
    dec  %rax
    jnz  .L1t
.L1kn:
    add  $8, %r10                  # advance to A[i][k+1]
    add  %r15, %rsi                # advance pB to next row of B
    dec  %rbx
    jnz  .L1k

    add  %r15, %r9                 # next E row
    dec  %r13
    jnz  .L1i

# ============================ Phase 2: F = C * D ============================
# F(j,l) += C(j,m) * D(m,l) accumulated over m in order, per element.
    lea  (,%r12,8), %r14           # nl*8 (F/G row stride)
    mov  136(%rsp), %r9            # pF row pointer
    mov  144(%rsp), %r10           # pC element pointer (C[j][m])
    mov  152(%rsp), %r11           # D base
    mov  40(%rsp), %r15            # nm
    mov  %rbp, %r13                # j = nj

.L2j:
    # Zero F row (nl doubles)
    mov  %r9, %rax
    mov  %r12, %rcx
    vpxor %xmm0, %xmm0, %xmm0
.L2z:
    vmovsd %xmm0, (%rax)
    add  $8, %rax
    dec  %rcx
    jnz  .L2z

    mov  %r11, %rdi                # pD row pointer (starts at row 0 for this j)
    mov  %r15, %rbx                # m = nm
.L2m:
    vmovddup (%r10), %ymm0         # broadcast C[j][m]
    mov  %r9, %rdx                 # pF element pointer (restart at row start)
    mov  %r12, %rax
    shr  $2, %rax
    jz   .L2tp
.L2l:
    vmovupd (%rdi), %ymm1          # D[m][l .. l+3]
    vmulpd %ymm0, %ymm1, %ymm2
    vaddpd (%rdx), %ymm2, %ymm2
    vmovupd %ymm2, (%rdx)
    add  $32, %rdi
    add  $32, %rdx
    dec  %rax
    jnz  .L2l
.L2tp:
    mov  %r12, %rax
    and  $3, %rax
    jz   .L2mn
.L2t:
    vmovsd (%rdi), %xmm1           # D[m][l]
    vmulpd %xmm0, %xmm1, %xmm1
    vaddsd (%rdx), %xmm1, %xmm1
    vmovsd %xmm1, (%rdx)
    add  $8, %rdi
    add  $8, %rdx
    dec  %rax
    jnz  .L2t
.L2mn:
    add  $8, %r10                  # advance to C[j][m+1]
    dec  %rbx                      # pD already advanced one full row
    jnz  .L2m

    add  %r14, %r9                 # next F row
    dec  %r13
    jnz  .L2j

# ============================ Phase 3: G = E * F ============================
# G(i,l) += E(i,j) * F(j,l) accumulated over j in order, per element.
    mov  48(%rsp), %r10            # pE element pointer (E[i][j])
    mov  160(%rsp), %r9            # pG row pointer
    lea  (,%r12,8), %r14           # nl*8
    mov  32(%rsp), %r13            # i = ni

.L3i:
    # Zero G row (nl doubles)
    mov  %r9, %rdx
    mov  %r12, %rcx
    vpxor %xmm0, %xmm0, %xmm0
.L3z:
    vmovsd %xmm0, (%rdx)
    add  $8, %rdx
    dec  %rcx
    jnz  .L3z

    mov  136(%rsp), %rsi           # F base (reset per i)
    mov  %rbp, %rbx                # j = nj
.L3j:
    vmovddup (%r10), %ymm0         # broadcast E[i][j]
    mov  %r9, %rdx                 # pG element pointer (row accumulates over j)
    mov  %rsi, %rdi                # pF element pointer (row j of F)
    mov  %r12, %rax
    shr  $2, %rax
    jz   .L3tp
.L3l:
    vmovupd (%rdi), %ymm1          # F[j][l .. l+3]
    vmulpd %ymm0, %ymm1, %ymm2
    vaddpd (%rdx), %ymm2, %ymm2
    vmovupd %ymm2, (%rdx)
    add  $32, %rdi
    add  $32, %rdx
    dec  %rax
    jnz  .L3l
.L3tp:
    mov  %r12, %rax
    and  $3, %rax
    jz   .L3jn
.L3t:
    vmovsd (%rdi), %xmm1           # F[j][l]
    vmulpd %xmm0, %xmm1, %xmm1
    vaddsd (%rdx), %xmm1, %xmm1
    vmovsd %xmm1, (%rdx)
    add  $8, %rdi
    add  $8, %rdx
    dec  %rax
    jnz  .L3t
.L3jn:
    add  $8, %r10                  # advance to E[i][j+1]
    add  %r14, %rsi                # next F row
    dec  %rbx
    jnz  .L3j

    add  %r14, %r9                 # next G row
    dec  %r13
    jnz  .L3i

    add  $64, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
    .size mm3, .-mm3
