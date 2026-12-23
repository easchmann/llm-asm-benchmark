# mm2 -- two-matrix-multiply kernel (2MM):
#   tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
#   D[i][j]   = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
#
# GNU assembler, AT&T syntax, x86-64 System V.
# Uses SSE/AVX/AVX2 (no AVX-512). No calls.
#
# Algorithm (vectorized over the output columns j, blocked as rank-1 updates):
#   Phase 1: for each row i of tmp:
#       zero tmp row
#       for each k: tmp[i][:] += (alpha * A[i][k]) * B[k][:]
#   Phase 2: for each row i of D:
#       D[i][:] *= beta
#       for each k: D[i][:] += tmp[i][k] * C[k][:]
#
# Main loops run 4 doubles per iteration with AVX (256-bit); remainders
# (count modulo 4) are handled with scalar (64-bit) instructions.

    .text
    .p2align 4
    .globl mm2
    .type mm2, @function
mm2:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $56, %rsp

    # Stack layout (rsp relative):
    #    0(%rsp) : B
    #    8(%rsp) : C
    #   16(%rsp) : D
    #   24(%rsp) : ni
    #   32(%rsp) : beta (double)
    #   40(%rsp) : nj
    # Incoming stack args: B at old rsp+8, C at +16, D at +24
    # (old rsp == rsp+104 here; +8 skips the return address).
    mov     112(%rsp), %rax
    mov     %rax, 0(%rsp)              # B
    mov     120(%rsp), %rax
    mov     %rax, 8(%rsp)              # C
    mov     128(%rsp), %rax
    mov     %rax, 16(%rsp)             # D

    mov     %rdi, 24(%rsp)             # ni
    mov     %rsi, 40(%rsp)             # nj
    vmovsd  %xmm1, 32(%rsp)            # beta

    # Register assignment:
    #   %ymm0 : alpha            %ymm1 : beta / working vector
    #   %ymm2 : broadcast scalar  %ymm3, %ymm4 : products / accumulators
    #   %rbx  : loop counter     %r12  : k counter
    #   %r13  : nk / nj          %r14  : running pointer (A rows, then tmp)
    #   %r15  : tmp / D row base %rax  : row stride in bytes
    #   %rdx  : vector count     %rbp  : scalar remainder count
    #   %r9   : running out ptr  %r10  : running B/C row base
    #   %rsi  : running in ptr   %rdi  : inner counters
    mov     %rdi, %rbx                 # i counter = ni
    mov     %r8, %r15                  # tmp base
    mov     %r9, %r14                  # A running pointer
    mov     %rdx, %r13                 # nk

    mov     %rsi, %rax
    shl     $3, %rax                   # strideB = 8*nj
    mov     %rsi, %rdx
    shr     $2, %rdx                   # vector count (nj / 4)
    mov     %rsi, %rbp
    and     $3, %rbp                   # scalar remainder (nj % 4)

    vbroadcastsd %xmm0, %ymm0         # ymm0 = alpha

# ---------------------------------------------------------------- Phase 1
.Li1:
    # zero tmp row (nj doubles at (%r15))
    mov     %r15, %r9
    vpxor   %xmm1, %xmm1, %xmm1
    mov     %rdx, %rdi
    test    %rdi, %rdi
    jz      .Lz1skip
.Lz1:
    vmovupd %ymm1, (%r9)
    add     $32, %r9
    dec     %rdi
    jnz     .Lz1
.Lz1skip:
    mov     %rbp, %rdi
    test    %rdi, %rdi
    jz      .Lz2skip
.Lz2:
    vmovsd  %xmm1, (%r9)
    add     $8, %r9
    dec     %rdi
    jnz     .Lz2
.Lz2skip:

    mov     0(%rsp), %r10              # B row base (k = 0)
    mov     %r13, %r12                 # k counter = nk
.Lk1:
    vbroadcastsd (%r14), %ymm2         # A[i][k]
    vmulpd  %ymm0, %ymm2, %ymm2        # alpha * A[i][k]

    # vector part: 4 columns at a time
    mov     %r15, %r9                  # tmp row
    mov     %r10, %rsi                 # B row
    mov     %rdx, %rdi
    test    %rdi, %rdi
    jz      .Lj1skip
.Lj1:
    vmovupd (%r9), %ymm1
    vmulpd  (%rsi), %ymm2, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    vmovupd %ymm1, (%r9)
    add     $32, %r9
    add     $32, %rsi
    dec     %rdi
    jnz     .Lj1
.Lj1skip:
    # scalar remainder: (nj % 4) columns
    mov     %rbp, %rdi
    test    %rdi, %rdi
    jz      .Ls1skip
.Ls1:
    vmovsd  (%r9), %xmm1
    vmulsd  (%rsi), %xmm2, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    vmovsd  %xmm1, (%r9)
    add     $8, %r9
    add     $8, %rsi
    dec     %rdi
    jnz     .Ls1
.Ls1skip:
    add     $8, %r14                   # next A element
    add     %rax, %r10                 # next B row
    dec     %r12
    jnz     .Lk1

    add     %rax, %r15                 # next tmp row
    dec     %rbx
    jnz     .Li1

# ---------------------------------------------------------------- Phase 2
    mov     16(%rsp), %r15             # D base
    mov     %r8, %r14                  # tmp running pointer
    mov     24(%rsp), %rbx             # i counter = ni
    mov     40(%rsp), %r13             # nj
    mov     %rcx, %rax
    shl     $3, %rax                   # strideC/D = 8*nl
    mov     %rcx, %rdx
    shr     $2, %rdx                   # vector count (nl / 4)
    mov     %rcx, %rbp
    and     $3, %rbp                   # scalar remainder (nl % 4)
    vmovsd  32(%rsp), %xmm1
    vbroadcastsd %xmm1, %ymm1         # ymm1 = beta

.Li2:
    # D[i][:] *= beta
    mov     %r15, %r9
    mov     %rdx, %rdi
    test    %rdi, %rdi
    jz      .Lsc2skip
.Lsc1:
    vmovupd (%r9), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%r9)
    add     $32, %r9
    dec     %rdi
    jnz     .Lsc1
.Lsc2skip:
    mov     %rbp, %rdi
    test    %rdi, %rdi
    jz      .Lsc4skip
.Lsc3:
    vmovsd  (%r9), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%r9)
    add     $8, %r9
    dec     %rdi
    jnz     .Lsc3
.Lsc4skip:

    mov     8(%rsp), %r10              # C row base (k = 0)
    mov     %r13, %r12                 # k counter = nj
.Lk2:
    vbroadcastsd (%r14), %ymm2         # tmp[i][k]

    # vector part: 4 columns at a time
    mov     %r15, %r9                  # D row
    mov     %r10, %rsi                 # C row
    mov     %rdx, %rdi
    test    %rdi, %rdi
    jz      .Lj2skip
.Lj2:
    vmovupd (%r9), %ymm4
    vmulpd  (%rsi), %ymm2, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r9)
    add     $32, %r9
    add     $32, %rsi
    dec     %rdi
    jnz     .Lj2
.Lj2skip:
    # scalar remainder: (nl % 4) columns
    mov     %rbp, %rdi
    test    %rdi, %rdi
    jz      .Ls2skip
.Ls2:
    vmovsd  (%r9), %xmm4
    vmulsd  (%rsi), %xmm2, %xmm3
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9)
    add     $8, %r9
    add     $8, %rsi
    dec     %rdi
    jnz     .Ls2
.Ls2skip:
    add     $8, %r14                   # next tmp element
    add     %rax, %r10                 # next C row
    dec     %r12
    jnz     .Lk2

    add     %rax, %r15                 # next D row
    dec     %rbx
    jnz     .Li2

    vzeroupper
    add     $56, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size mm2, .-mm2
