# syrk.S
#
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Computes  C <- beta*C + alpha * A * A^T  for the lower triangle (j <= i)
# of the n x n matrix C, where A is n x m, both row-major.
# Upper-triangle entries of C are left untouched.
#
# GNU assembler, AT&T syntax, System V AMD64, AVX/FMA (no AVX-512), no calls.
#
# Register usage (callee-saved ones pushed/popped):
#   rdi = n          (outer bound, kept)
#   rsi = m          (k-loop bound, kept)
#   xmm0 = alpha     (kept)
#   xmm1 = beta      (kept)
#   rbx = i          outer loop counter
#   rbp = byteC = n*8
#   r13 = C row base pointer      (advances by byteC per row)
#   r14 = A row-i base pointer    (advances by byteA per row)
#   r15 = byteA = m*8
#   r11 = A row-j base pointer    (starts at Ai each row, walks back per j)
#   r10 = C element pointer       (walks along row i)
#   r8  = Ai + k*8 walk pointer
#   r9  = Aj + k*8 walk pointer
#   rax, rcx = loop counters / scratch
#   xmm2 = dot-product accumulator, xmm4/xmm5/ymm3/ymm5/ymm6 = temporaries

    .text
    .globl  syrk
    .type   syrk, @function

syrk:
    push    %rbx
    push    %rbp
    push    %r14
    push    %r15

    mov     %rdx, %r13                  # r13 = C base (current row base)
    mov     %rcx, %r14                  # r14 = A base (current row-i base)
    mov     %rdi, %rbp
    shl     $3, %rbp                    # rbp = byteC = n * 8
    mov     %rsi, %r15
    shl     $3, %r15                    # r15 = byteA = m * 8
    xor     %ebx, %ebx                  # i = 0

.Louter:                                # row i = rbx, rows 0..n-1
    lea     1(%rbx), %rcx               # j-loop trip count = i + 1
    mov     %r14, %r11                  # Aj starts at Ai (first j is the diagonal)
    mov     %r13, %r10                  # C element pointer for row i

.Ljloop:                                # j loop: i+1 updates per row
    mov     %r14, %r8                   # walk pointer into row i of A
    mov     %r11, %r9                   # walk pointer into row j of A
    vpxor   %xmm3, %xmm3, %xmm3         # zero 256-bit vector accumulator

    # ---- vector part: k = 0 .. (m & ~3) - 1 in steps of 4 ----
    mov     %rsi, %rax
    shr     $2, %rax                    # floor(m / 4) vector iterations
    test    %rax, %rax
    je      .Lreduce
.Lvec:
    vmovupd (%r8), %ymm5                # Ai[k..k+3]
    vmovupd (%r9), %ymm6                # Aj[k..k+3]
    vfmadd231pd %ymm6, %ymm5, %ymm3     # acc += vecA * vecB
    add     $32, %r8
    add     $32, %r9
    dec     %rax
    jne     .Lvec

.Lreduce:
    # horizontal reduction: ymm3 = [k0 k1 | k2 k3] -> total in xmm2[63:0]
    vextractf128 $1, %ymm3, %xmm2       # xmm2 = [k2 k3]
    vaddpd  %xmm3, %xmm2, %xmm2         # xmm2 = [k0+k2, k1+k3]
    vhaddpd %xmm2, %xmm2, %xmm2         # xmm2[63:0] = full sum

    # ---- scalar tail: last (m & 3) elements ----
    mov     %rsi, %rax
    and     $3, %rax
    test    %rax, %rax
    je      .Lnotail
.Lstail:
    vmovsd  (%r8), %xmm4
    vmovsd  (%r9), %xmm5
    vfmadd231sd %xmm5, %xmm4, %xmm2     # acc += Ai[k] * Aj[k]
    add     $8, %r8
    add     $8, %r9
    dec     %rax
    jne     .Lstail

.Lnotail:
    # C[i][j] = beta * C[i][j] + alpha * s
    vmulsd  %xmm0, %xmm2, %xmm2         # xmm2 = alpha * s
    vmovsd  (%r10), %xmm4               # load C[i][j]
    vfmadd213sd %xmm2, %xmm1, %xmm4     # xmm4 = beta * C[i][j] + alpha * s
    vmovsd  %xmm4, (%r10)               # store back to C[i][j]

    add     $8, %r10                    # next C element in this row
    sub     %r15, %r11                  # Aj -= byteA   (next lower j)
    dec     %rcx
    jne     .Ljloop

    # ---- advance to next row ----
    add     %rbp, %r13                  # C row base += byteC
    add     %r15, %r14                  # Ai base    += byteA
    inc     %rbx
    cmp     %rdi, %rbx
    jb      .Louter

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %rbp
    pop     %rbx
    ret

    .size   syrk, .-syrk
