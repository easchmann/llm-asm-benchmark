    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    # RAX = row stride in bytes (8*n)
    movq    %rdi, %rax
    shlq    $3, %rax

    # R11 = n rounded down to a multiple of four
    movq    %rdi, %r11
    andq    $-4, %r11

    # R10 = number of rows remaining
    movq    %rdi, %r10

.Lrow_loop:
    xorl    %ecx, %ecx              # j = 0; RCX no longer holds tmp
    vxorpd  %ymm2, %ymm2, %ymm2     # A dot-product accumulator
    vxorpd  %ymm3, %ymm3, %ymm3     # B dot-product accumulator

.Lvector_loop:
    cmpq    %r11, %rcx
    jae     .Lreduce

    vmovupd (%r8,%rcx,8), %ymm4     # x[j..j+3]

    vmovupd (%rsi,%rcx,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmovupd (%rdx,%rcx,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $4, %rcx
    jmp     .Lvector_loop

.Lreduce:
    # Reduce the four A lanes to one scalar in XMM2.
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    # Reduce the four B lanes to one scalar in XMM3.
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vpermilpd $1, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

.Lscalar_tail:
    cmpq    %rdi, %rcx
    jae     .Lstore_result

    vmovsd  (%r8,%rcx,8), %xmm4

    vmovsd  (%rsi,%rcx,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    vmovsd  (%rdx,%rcx,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    incq    %rcx
    jmp     .Lscalar_tail

.Lstore_result:
    # y[i] = alpha*dot(A[i],x) + beta*dot(B[i],x)
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9)

    addq    %rax, %rsi              # Next A row
    addq    %rax, %rdx              # Next B row
    addq    $8, %r9                 # Next y element

    decq    %r10
    jnz     .Lrow_loop

    vzeroupper
    ret
    .size gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
