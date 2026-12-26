.file   "atax.S"
.text
.globl  atax
.type   atax, @function

atax:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # r12 = m
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %r14          # r14 = A
    movq    %rcx, %r15          # r15 = x
    # r8 = y, r9 = tmp

    # ---- Phase 1: Zero y (n doubles) ----
    movq    %r13, %r10          # r10 = n (count)
    vpxor   %ymm0, %ymm0, %ymm0 # zero ymm0
    xorq    %r11, %r11          # r11 = byte offset
    cmpq    $4, %r10
    jb      .Lzero_tail
.Lzero_vec:
    vmovupd %ymm0, (%r8, %r11)
    addq    $32, %r11
    subq    $4, %r10
    cmpq    $4, %r10
    jae     .Lzero_vec
    testq   %r10, %r10
    jle     .Lzero_done
.Lzero_tail:
    testq   %r10, %r10
    jle     .Lzero_done
    movq    $0, (%r8, %r11)
    addq    $8, %r11
    decq    %r10
    testq   %r10, %r10
    jle     .Lzero_done
    movq    $0, (%r8, %r11)
    addq    $8, %r11
    decq    %r10
    testq   %r10, %r10
    jle     .Lzero_done
    movq    $0, (%r8, %r11)
.Lzero_done:

    # ---- Phase 2: Row loop ----
    xorl    %r10d, %r10d        # i = 0

.Lrow_loop:
    cmpq    %r12, %r10
    jae     .Lrow_done

    # ---- Phase 2a: tmp[i] = dot(A[i*n:], x) ----
    movq    %r10, %rax
    imulq   %r13, %rax
    lea     (%r14, %rax, 8), %rbx   # rbx = &A[i*n]
    movq    %r15, %rcx              # rcx = x
    movq    %r13, %rdx              # rdx = n

    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1
    vpxor   %ymm2, %ymm2, %ymm2
    vpxor   %ymm3, %ymm3, %ymm3

    # 16-wide main loop (4 x 256-bit)
    cmpq    $16, %rdx
    jb      .Ldot_4
.Ldot_16:
    vmovupd (%rbx), %ymm4
    vmulpd  (%rcx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd 32(%rbx), %ymm4
    vmulpd  32(%rcx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    vmovupd 64(%rbx), %ymm4
    vmulpd  64(%rcx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    vmovupd 96(%rbx), %ymm4
    vmulpd  96(%rcx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    addq    $128, %rbx
    addq    $128, %rcx
    subq    $16, %rdx
    cmpq    $16, %rdx
    jae     .Ldot_16

    # 4-wide tail
.Ldot_4:
    cmpq    $4, %rdx
    jb      .Ldot_scalar
.Ldot_4loop:
    vmovupd (%rbx), %ymm4
    vmulpd  (%rcx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $32, %rbx
    addq    $32, %rcx
    subq    $4, %rdx
    cmpq    $4, %rdx
    jae     .Ldot_4loop

    # Scalar tail (0-3 elements)
    testq   %rdx, %rdx
    jle     .Ldot_sum
.Ldot_scalar:
    vmovsd  (%rbx), %xmm4
    vmulsd  (%rcx), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    addq    $8, %rbx
    addq    $8, %rcx
    decq    %rdx
    testq   %rdx, %rdx
    jle     .Ldot_sum
    vmovsd  (%rbx), %xmm4
    vmulsd  (%rcx), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    addq    $8, %rbx
    addq    $8, %rcx
    decq    %rdx
    testq   %rdx, %rdx
    jle     .Ldot_sum
    vmovsd  (%rbx), %xmm4
    vmulsd  (%rcx), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    # Horizontal sum: reduce 4 ymm registers (16 doubles) to scalar
.Ldot_sum:
    vaddpd   %ymm1, %ymm0, %ymm0       # ymm0 = ymm0 + ymm1 (4 doubles)
    vaddpd   %ymm2, %ymm3, %ymm3       # ymm3 = ymm2 + ymm3 (4 doubles)
    vaddpd   %ymm3, %ymm0, %ymm0       # ymm0 = 4 doubles
    vextractf128 $1, %ymm0, %xmm4      # xmm4 = upper 2 doubles
    vaddpd   %xmm4, %xmm0, %xmm0       # xmm0 = [s0+s2, s1+s3]
    vshufpd  $1, %xmm0, %xmm0, %xmm1   # xmm1 = [s1+s3, s0+s2]
    vaddsd   %xmm1, %xmm0, %xmm0       # xmm0[0] = total sum

    # Store to tmp[i]
    movq    %r10, %rax
    vmovsd  %xmm0, (%r9, %rax, 8)

    # ---- Phase 2b: y[j] += A[i*n+j] * tmp[i] ----
    movq    %r10, %rax
    imulq   %r13, %rax
    lea     (%r14, %rax, 8), %rbx   # rbx = &A[i*n]
    movq    %r10, %rax
    vmovsd  (%r9, %rax, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4       # ymm4 = [tmp[i], tmp[i], tmp[i], tmp[i]]
    xorq    %rcx, %rcx              # rcx = byte offset
    movq    %r13, %rdx              # rdx = n

    cmpq    $4, %rdx
    jb      .Ly_tail
.Ly_loop:
    vmovupd (%rbx, %rcx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vmovupd (%r8, %rcx), %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r8, %rcx)
    addq    $32, %rcx
    subq    $4, %rdx
    cmpq    $4, %rdx
    jae     .Ly_loop
.Ly_tail:
    testq   %rdx, %rdx
    jle     .Ly_done
    vmovsd  (%rbx, %rcx), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vmovsd  (%r8, %rcx), %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%r8, %rcx)
    addq    $8, %rcx
    decq    %rdx
    testq   %rdx, %rdx
    jle     .Ly_done
    vmovsd  (%rbx, %rcx), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vmovsd  (%r8, %rcx), %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%r8, %rcx)
    addq    $8, %rcx
    decq    %rdx
    testq   %rdx, %rdx
    jle     .Ly_done
    vmovsd  (%rbx, %rcx), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vmovsd  (%r8, %rcx), %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%r8, %rcx)
.Ly_done:

    incq    %r10
    jmp     .Lrow_loop
.Lrow_done:

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size atax, .-atax
