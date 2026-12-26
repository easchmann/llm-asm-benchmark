    .text
    .globl bicg
    .type bicg, @function

bicg:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    movq    %rdi, %r12      # m
    movq    %rsi, %r13      # n
    movq    %rdx, %r14      # A (current row pointer)
    movq    %rcx, %r15      # s
    movq    %r8,  %rbx      # q
    # %r9 already holds p
    movq    48(%rsp), %r11  # r  (7th argument, passed on stack)

    # ---- zero s[0..m-1] ----
    movq    %r15, %rdi
    movq    %r12, %rsi
    vxorpd  %ymm0, %ymm0, %ymm0
.Lzero_loop:
    cmpq    $4, %rsi
    jl      .Lzero_tail
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    subq    $4, %rsi
    jmp     .Lzero_loop
.Lzero_tail:
    testq   %rsi, %rsi
    jz      .Lzero_done
    xorpd   %xmm1, %xmm1
.Lzero_tail_loop:
    movsd   %xmm1, (%rdi)
    addq    $8, %rdi
    decq    %rsi
    jnz     .Lzero_tail_loop
.Lzero_done:

.Louter_loop:
    testq   %r13, %r13
    jz      .Louter_done

    # ---- q[i] = dot(A[i,:], p) ----
    vxorpd  %ymm2, %ymm2, %ymm2
    movq    %r14, %rdi      # row pointer
    movq    %r9,  %rsi      # p pointer
    movq    %r12, %rdx      # counter = m
.Ldot_loop:
    cmpq    $4, %rdx
    jl      .Ldot_tail_prep
    vmovupd (%rdi), %ymm3
    vmovupd (%rsi), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    addq    $32, %rdi
    addq    $32, %rsi
    subq    $4, %rdx
    jmp     .Ldot_loop
.Ldot_tail_prep:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    testq   %rdx, %rdx
    jz      .Ldot_store
.Ldot_tail_loop:
    movsd   (%rdi), %xmm3
    movsd   (%rsi), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rdx
    jnz     .Ldot_tail_loop
.Ldot_store:
    movsd   %xmm2, (%rbx)

    # ---- s[j] += A[i,j] * r[i] ----
    vbroadcastsd (%r11), %ymm6
    movq    %r14, %rdi      # row pointer
    movq    %r15, %rsi      # s pointer
    movq    %r12, %rdx      # counter = m
.Lupd_loop:
    cmpq    $4, %rdx
    jl      .Lupd_tail
    vmovupd (%rdi), %ymm7
    vmovupd (%rsi), %ymm8
    vmulpd  %ymm6, %ymm7, %ymm9
    vaddpd  %ymm9, %ymm8, %ymm8
    vmovupd %ymm8, (%rsi)
    addq    $32, %rdi
    addq    $32, %rsi
    subq    $4, %rdx
    jmp     .Lupd_loop
.Lupd_tail:
    testq   %rdx, %rdx
    jz      .Lupd_done
.Lupd_tail_loop:
    movsd   (%rdi), %xmm7
    mulsd   %xmm6, %xmm7
    movsd   (%rsi), %xmm8
    addsd   %xmm7, %xmm8
    movsd   %xmm8, (%rsi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rdx
    jnz     .Lupd_tail_loop
.Lupd_done:

    leaq    (%r14,%r12,8), %r14   # next row of A
    addq    $8, %rbx              # next q element
    addq    $8, %r11              # next r element
    decq    %r13
    jmp     .Louter_loop

.Louter_done:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size bicg, .-bicg
