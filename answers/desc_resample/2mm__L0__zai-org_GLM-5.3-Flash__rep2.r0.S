# mm2 — PolyBench-style 2MM kernel
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# tmp = alpha * A * B      (ni x nk  *  nk x nj)
# D   = beta * D + tmp * C (ni x nj  *  nj x nl)
#
# GNU assembler, AT&T syntax, x86-64 System V, AVX (no AVX-512, no FMA3).

    .text
    .globl  mm2
    .type   mm2, @function
    .align  16
mm2:
    # Save callee-saved registers and make room for alpha/beta spill slots.
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $16, %rsp

    # At entry: 8(%rsp)=B, 16(%rsp)=C, 24(%rsp)=D
    # After 6 pushes + sub 16 (rsp moved up by 64):
    #   72(%rsp)=B, 80(%rsp)=C, 88(%rsp)=D
    movsd   %xmm0, (%rsp)               # spill alpha
    movsd   %xmm1, 8(%rsp)              # spill beta
    vbroadcastsd (%rsp), %ymm15         # ymm15 = alpha (all lanes)
    vbroadcastsd 8(%rsp), %ymm14        # ymm14 = beta  (all lanes)

    mov     72(%rsp), %r10              # r10 = B
    mov     80(%rsp), %r11              # r11 = C
    mov     %rdi, %r12                  # r12 = ni
    mov     %rsi, %r13                  # r13 = nj
    mov     %rdx, %r14                  # r14 = nk
    mov     %rcx, %r15                  # r15 = nl
    mov     %r13, %rbx
    shl     $3, %rbx                    # rbx = B row stride in bytes (nj*8)

    # ---------------------------------------------------------------
    # Phase 1: tmp[i][j] = sum_k alpha * A[i][k] * B[k][j]
    # Vectorize over j in blocks of 4; walk A row and B rows.
    # ---------------------------------------------------------------
    xor     %rbp, %rbp                  # i = 0
.Lp1row:
    cmp     %r12, %rbp
    jge     .Lp1done

    # Trow = tmp + i*nj*8  (rdi = row base, reused across jb loop)
    mov     %rbp, %rax
    imul    %r13, %rax
    shl     $3, %rax
    lea     (%r8,%rax), %rdi            # rdi = tmp row i
    xor     %rcx, %rcx                  # rcx = jb (column index)

.Lp1jb:
    mov     %r13, %rax
    sub     $4, %rax                    # rax = nj - 4
    cmp     %rax, %rcx
    jg      .Lp1sc                      # jb > nj-4 -> scalar remainder

    # Recompute Arow = A + i*nk*8 (rdx is walked inside k loop)
    mov     %rbp, %rax
    imul    %r14, %rax
    shl     $3, %rax
    lea     (%r9,%rax), %rdx            # rdx = A row i
    lea     (%r10,%rcx,8), %rsi         # rsi = B + jb*8
    vxorpd  %ymm0, %ymm0, %ymm0         # accumulator = 0
    mov     %r14, %rax                  # k = nk
.Lp1k:
    vbroadcastsd (%rdx), %ymm2          # ymm2 = A[i][k]
    vmulpd  %ymm15, %ymm2, %ymm2        # ymm2 = alpha * A[i][k]
    vmulpd  (%rsi), %ymm2, %ymm3        # ymm3 = alpha*A[i][k] * B[k][jb..]
    vaddpd  %ymm3, %ymm0, %ymm0
    add     $8, %rdx
    add     %rbx, %rsi                  # next B row
    dec     %rax
    jnz     .Lp1k

    vmovupd %ymm0, (%rdi,%rcx,8)        # store tmp[i][jb..jb+3]
    add     $4, %rcx
    jmp     .Lp1jb

.Lp1sc:
    cmp     %r13, %rcx
    jge     .Lp1rowend

    # Scalar tail: tmp[i][j] for single column j = rcx
    mov     %rbp, %rax
    imul    %r14, %rax
    shl     $3, %rax
    lea     (%r9,%rax), %rdx            # rdx = A row i
    lea     (%r10,%rcx,8), %rsi         # rsi = B + j*8
    vxorpd  %xmm0, %xmm0, %xmm0         # sum = 0
    mov     %r14, %rax                  # k = nk
.Lp1ks:
    vmovsd  (%rdx), %xmm2               # A[i][k]
    vmulsd  (%rsp), %xmm2, %xmm2        # *= alpha
    vmulsd  (%rsi), %xmm2, %xmm2        # *= B[k][j]
    vaddsd  %xmm2, %xmm0, %xmm0
    add     $8, %rdx
    add     %rbx, %rsi
    dec     %rax
    jnz     .Lp1ks

    vmovsd  %xmm0, (%rdi,%rcx,8)
    inc     %rcx
    jmp     .Lp1sc

.Lp1rowend:
    inc     %rbp
    jmp     .Lp1row

.Lp1done:
    # ---------------------------------------------------------------
    # Phase 2: D[i][j] = beta*D[i][j] + sum_k tmp[i][k] * C[k][j]
    # ---------------------------------------------------------------
    mov     88(%rsp), %r14              # r14 = D base (nk no longer needed)
    mov     %r15, %rbx
    shl     $3, %rbx                    # rbx = C row stride in bytes (nl*8)
    xor     %rbp, %rbp                  # i = 0

.Lp2row:
    cmp     %r12, %rbp
    jge     .Ldone

    # Drow = D + i*nl*8 (rdx = row base, reused across jb loop)
    mov     %rbp, %rax
    imul    %r15, %rax
    shl     $3, %rax
    lea     (%r14,%rax), %rdx           # rdx = D row i
    xor     %rcx, %rcx                  # rcx = jb (column index)

.Lp2jb:
    mov     %r15, %rax
    sub     $4, %rax                    # rax = nl - 4
    cmp     %rax, %rcx
    jg      .Lp2sc                      # jb > nl-4 -> scalar remainder

    # Recompute Trow = tmp + i*nj*8 (rdi is walked inside k loop)
    mov     %rbp, %rax
    imul    %r13, %rax
    shl     $3, %rax
    lea     (%r8,%rax), %rdi            # rdi = tmp row i
    vmovupd (%rdx,%rcx,8), %ymm0        # load D[i][jb..jb+3]
    vmulpd  %ymm14, %ymm0, %ymm0        # *= beta
    lea     (%r11,%rcx,8), %rsi         # rsi = C + jb*8
    mov     %r13, %rax                  # k = nj
.Lp2k:
    vbroadcastsd (%rdi), %ymm2          # ymm2 = tmp[i][k]
    vmulpd  (%rsi), %ymm2, %ymm3        # ymm3 = tmp[i][k] * C[k][jb..]
    vaddpd  %ymm3, %ymm0, %ymm0
    add     $8, %rdi
    add     %rbx, %rsi                  # next C row
    dec     %rax
    jnz     .Lp2k

    vmovupd %ymm0, (%rdx,%rcx,8)        # store D[i][jb..jb+3]
    add     $4, %rcx
    jmp     .Lp2jb

.Lp2sc:
    cmp     %r15, %rcx
    jge     .Lp2rowend

    # Scalar tail: single column j = rcx
    mov     %rbp, %rax
    imul    %r13, %rax
    shl     $3, %rax
    lea     (%r8,%rax), %rdi            # rdi = tmp row i
    mov     %rbp, %rax
    imul    %r15, %rax
    shl     $3, %rax
    lea     (%r14,%rax), %rdx           # rdx = D row i
    lea     (%r11,%rcx,8), %rsi         # rsi = C + j*8
    vmovsd  (%rdx,%rcx,8), %xmm0        # D[i][j]
    vmulsd  8(%rsp), %xmm0, %xmm0       # *= beta
    mov     %r13, %rax                  # k = nj
.Lp2ks:
    vmovsd  (%rdi), %xmm2               # tmp[i][k]
    vmulsd  (%rsi), %xmm2, %xmm2        # *= C[k][j]
    vaddsd  %xmm2, %xmm0, %xmm0
    add     $8, %rdi
    add     %rbx, %rsi
    dec     %rax
    jnz     .Lp2ks

    vmovsd  %xmm0, (%rdx,%rcx,8)
    inc     %rcx
    jmp     .Lp2sc

.Lp2rowend:
    inc     %rbp
    jmp     .Lp2row

.Ldone:
    add     $16, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   mm2, .-mm2
