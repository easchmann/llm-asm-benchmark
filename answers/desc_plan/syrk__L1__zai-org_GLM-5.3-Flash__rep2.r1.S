# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k],  for j <= i only.
# Upper triangle of C left untouched.
#
# GNU assembler, AT&T syntax, System V AMD64:
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# Uses AVX (256-bit ymm) for the k dot product (4 doubles per block),
# scalar doubles for the tail and for the triangular C update.
# No AVX-512, no FMA3, no calls.

    .text
    .globl syrk
    .type  syrk, @function
syrk:
    # ---- prologue -------------------------------------------------------
    # 5 pushes: entry rsp % 16 == 8, after 5*8 bytes rsp % 16 == 0.
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14

    # xmm0 = alpha, xmm1 = beta stay live for the whole routine
    # (no calls, so caller-saved xmm/ymm regs cannot be clobbered).

    # ---- set up constants / pointers ------------------------------------
    mov     %rdi, %r8               # r8  = n  (outer row counter)
    test    %r8, %r8
    jz      .Ldone                  # guard n <= 0 (spec says n >= 1)

    mov     %rsi, %r13              # r13 = m  (needed for k-loop split)
    mov     %rdi, %r12
    shl     $3, %r12                # r12 = 8*n = C row stride in bytes
    mov     %rsi, %r14
    shl     $3, %r14                # r14 = 8*m = A row stride in bytes
    mov     %rsi, %r10
    and     $3, %r10                # r10 = m & 3 (scalar tail count)

    mov     %rcx, %rbx              # rbx = &A[i][0], advanced by r14 per row
    mov     %rdx, %rbp              # rbp = &C[i][0], advanced by r12 per row
    xor     %esi, %esi              # rsi = i (current row index)

.Lrow:
    lea     1(%rsi), %r9            # r9 = i+1 = number of j iterations
    # rax = A base = rbx - i*r14   (rbx is A + i*8m at this point)
    mov     %rsi, %rax
    imul    %r14, %rax
    neg     %rax
    add     %rbx, %rax              # rax = &A[j][0], advanced by r14 per j
    mov     %rbp, %rdi              # rdi = &C[i][j], advanced by 8 per j

.Ljloop:
    vpxor   %ymm2, %ymm2, %ymm2     # ymm2 = vector dot accumulator (zeroed)
    vpxor   %xmm3, %xmm3, %xmm3     # xmm3 = scalar tail accumulator

    # --- vector part of the k loop: floor(m/4) blocks of 4 doubles ---
    mov     %r13, %rcx
    shr     $2, %rcx                # rcx = KVEC
    mov     %rbx, %rdx              # rdx = &A[i][0]
    mov     %rax, %r11              # r11 = &A[j][0]
    test    %rcx, %rcx
    jz      .Ltail
.Lvloop:
    vmovupd (%rdx), %ymm4          # 4 doubles of A row i
    vmovupd (%r11), %ymm5          # 4 doubles of A row j
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    add     $32, %rdx
    add     $32, %r11
    dec     %rcx
    jnz     .Lvloop

.Ltail:
    # --- scalar tail: m & 3 remaining elements ---
    mov     %r10, %rcx
    test    %rcx, %rcx
    jz      .Lreduce
.Lsloop:
    movsd   (%rdx), %xmm4
    mulsd   (%r11), %xmm4
    addsd   %xmm4, %xmm3
    add     $8, %rdx
    add     $8, %r11
    dec     %rcx
    jnz     .Lsloop

.Lreduce:
    # horizontal reduction of ymm2 (4 lanes b0..b3) to a scalar:
    #   after vextractf128+vaddpd: xmm4 = (b0+b2, b1+b3)
    #   a single vhaddpd with both operands identical puts the full sum
    #   (lane_hi + lane_lo) into the low lane.
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm2, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4     # xmm4 lane0 = b0+b1+b2+b3
    vaddsd  %xmm3, %xmm4, %xmm4     # fold in the scalar tail

    # result = beta*Cij + alpha*dot
    vmulsd  %xmm0, %xmm4, %xmm4     # alpha * dot
    vmovsd  (%rdi), %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5     # beta * C[i][j]
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%rdi)           # scalar 8-byte store: only j <= i written

    add     $8, %rdi                # next column of C row i
    add     %r14, %rax              # next row j of A
    dec     %r9
    jnz     .Ljloop

    # --- advance to next row i ---
    add     %r14, %rbx
    add     %r12, %rbp
    inc     %rsi
    dec     %r8
    jnz     .Lrow

.Ldone:
    # ---- epilogue -------------------------------------------------------
    # pop in exact reverse order of the pushes
    # (push order: rbx, rbp, r12, r13, r14)
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size syrk, .-syrk
