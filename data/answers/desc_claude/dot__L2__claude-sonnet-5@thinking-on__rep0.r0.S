.text
.globl dot
.type dot,@function
dot:
    # rdi = n, rsi = x, rdx = y
    vxorpd %ymm0, %ymm0, %ymm0      # accumulator (4 doubles)
    xor    %rax, %rax               # index i = 0

    mov    %rdi, %r8
    and    $-4, %r8                 # r8 = n rounded down to multiple of 4

.vec_loop:
    cmp    %r8, %rax
    jge    .after_vec

    vmovupd (%rsi,%rax,8), %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    add    $4, %rax
    jmp    .vec_loop

.after_vec:
    # Horizontal-sum ymm0 into xmm0 (scalar double)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.scalar_loop:
    cmp    %rdi, %rax
    jge    .done

    movsd  (%rsi,%rax,8), %xmm1
    movsd  (%rdx,%rax,8), %xmm2
    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0

    inc    %rax
    jmp    .scalar_loop

.done:
    vzeroupper
    ret

.size dot, .-dot
