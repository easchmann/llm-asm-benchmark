# mm2 -- D = beta*D + (alpha*A*B)*C, with tmp as scratch.
# GNU assembler, AT&T syntax, x86-64 System V. Uses AVX/AVX2 (no AVX-512).
#
# JV args: ni=%rdi, nj=%rsi, nk=%rdx, nl=%rcx,
#          alpha=xmm0, beta=xmm1, tmp=%r8, A=%r9, B=[rsp+8], C=[rsp+16], D=[rsp+24]

    .text
    .globl mm2
    .type mm2, @function
mm2:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save integer/matrix arguments
    mov     %rdi, %r12                  # r12 = ni
    mov     %rsi, %r13                  # r13 = nj
    mov     %rdx, %r14                  # r14 = nk
    mov     %rcx, %r15                  # r15 = nl
    mov     56(%rsp), %rbx              # rbx = B   (stack arg, +8 per push x6)
    mov     64(%rsp), %rbp              # rbp = C
    mov     72(%rsp), %rdi              # rdi = D

    # Scalar/broadcast constants
    vbroadcastsd %xmm0, %ymm0            # ymm0 = alpha (low xmm0 = alpha for tails)
    vbroadcastsd %xmm1, %ymm1            # ymm1 = beta
    vxorpd  %xmm2, %xmm2, %xmm2          # ymm2 = 0.0

    # Red-zone constants: full byte counts of the vector parts
    mov     %r13, %r10
    and     $-4, %r10
    shl     $3, %r10
    mov     %r10, -8(%rsp)              # 8*(nj & ~3)
    mov     %r15, %r10
    and     $-4, %r10
    shl     $3, %r10
    mov     %r10, -16(%rsp)             # 8*(nl & ~3)

# ================= PHASE 1: tmp = alpha * A * B =================
    mov     %r8, %rsi                   # rsi = tmp row base (advanced 8*nj per i)
    mov     %r9, %rdx                   # rdx = A walker (walks all of A)
    mov     %r12, %rax                  # i counter
.Li1:
    # zero-init current tmp row: vector part
    mov     %r13, %rcx
    and     $-4, %rcx
    mov     %rsi, %r10
    jz      .Lz1
.Lz0:
    vmovupd %ymm2, (%r10)
    add     $32, %r10
    sub     $4, %rcx
    jnz     .Lz0
.Lz1:
    # zero-init current tmp row: scalar tail (0..3 elements)
    mov     %r13, %rcx
    and     $3, %rcx
    jz      .Lz2
.Lzt:
    vmovsd  %xmm2, (%r10)
    add     $8, %r10
    dec     %rcx
    jnz     .Lzt
.Lz2:
    mov     %rbx, %r11                  # r11 = B row base for current k
    mov     %r14, %rcx                  # k counter = nk
.Lk1:
    vmulsd  (%rdx), %xmm0, %xmm3        # xmm3 = alpha * A[i][k]
    vbroadcastsd %xmm3, %ymm3
    add     $8, %rdx
    # vector part of j loop (test-before-entry)
    mov     -8(%rsp), %r10              # r10 = 8*full(nj), used as descending offset
    test    %r10, %r10
    jz      .Lv1out
.Lv1:
    vmovupd -32(%r11,%r10), %ymm4       # B[k][j..j+3]
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd -32(%rsi,%r10), %ymm5       # tmp[i][j..j+3]
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, -32(%rsi,%r10)
    sub     $32, %r10
    jnz     .Lv1
.Lv1out:
    # scalar tail of j loop (test-before-entry)
    mov     -8(%rsp), %r10              # r10 = 8*full(nj), ascending offset
    push    %rcx
    mov     %r13, %rcx
    and     $3, %rcx
    jz      .Lt1out
.Lt1:
    vmovsd  (%r11,%r10), %xmm4          # B[k][j]
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  (%rsi,%r10), %xmm5          # tmp[i][j]
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%rsi,%r10)
    add     $8, %r10
    dec     %rcx
    jnz     .Lt1
.Lt1out:
    pop     %rcx
    add     %r10, %r11                  # advance B row base by 8*nj
    dec     %rcx
    jnz     .Lk1
    add     %r10, %rsi                  # advance tmp row base by 8*nj (r10 == 8*nj here)
    dec     %rax
    jnz     .Li1

# ================= PHASE 2: D = beta*D + tmp*C =================
    mov     %rdi, %rsi                  # rsi = D row base (advanced 8*nl per i)
    mov     %r8, %rdx                   # rdx = tmp walker (walks all of tmp)
    mov     %r12, %rax                  # i counter
.Li2:
    # pass 1: scale current D row by beta (vector part, test-before-entry)
    mov     -16(%rsp), %r10
    test    %r10, %r10
    jz      .Lb1
.Lb0:
    vmovupd -32(%rsi,%r10), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4
    vmovupd %ymm4, -32(%rsi,%r10)
    sub     $32, %r10
    jnz     .Lb0
.Lb1:
    # pass 1: scalar beta tail (0..3 elements, test-before-entry)
    mov     -16(%rsp), %r10
    push    %rcx
    mov     %r15, %rcx
    and     $3, %rcx
    jz      .Lb2
.Lbs:
    vmovsd  (%rsi,%r10), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%rsi,%r10)
    add     $8, %r10
    dec     %rcx
    jnz     .Lbs
.Lb2:
    pop     %rcx
    mov     %rbp, %r11                  # r11 = C row base for current k
    mov     %r13, %rcx                  # k counter = nj
.Lk2:
    vbroadcastsd (%rdx), %ymm3          # ymm3 = tmp[i][k] (all lanes; low xmm3 = scalar)
    add     $8, %rdx
    # vector part of j loop (test-before-entry)
    mov     -16(%rsp), %r10
    test    %r10, %r10
    jz      .Lv2out
.Lv2:
    vmovupd -32(%r11,%r10), %ymm5       # C[k][j..j+3]
    vmulpd  %ymm3, %ymm5, %ymm5
    vmovupd -32(%rsi,%r10), %ymm4       # D[i][j..j+3]
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, -32(%rsi,%r10)
    sub     $32, %r10
    jnz     .Lv2
.Lv2out:
    # scalar tail of j loop (test-before-entry)
    mov     -16(%rsp), %r10
    push    %rcx
    mov     %r15, %rcx
    and     $3, %rcx
    jz      .Lt2out
.Lt2:
    vmovsd  (%r11,%r10), %xmm5          # C[k][j]
    vmulsd  %xmm3, %xmm5, %xmm5
    vmovsd  (%rsi,%r10), %xmm4          # D[i][j]
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rsi,%r10)
    add     $8, %r10
    dec     %rcx
    jnz     .Lt2
.Lt2out:
    pop     %rcx
    add     %r10, %r11                  # advance C row base by 8*nl
    dec     %rcx
    jnz     .Lk2
    add     %r10, %rsi                  # advance D row base by 8*nl (r10 == 8*nl here)
    dec     %rax
    jnz     .Li2

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
