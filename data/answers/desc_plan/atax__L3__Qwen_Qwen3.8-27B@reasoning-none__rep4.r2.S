.text
.globl atax
.type atax, @function

atax:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10

    movq    %rdi, %r12        # m
    movq    %rsi, %r13        # n
    movq    %rdx, %r14        # A
    movq    %rcx, %r15        # x
    movq    %r8,  %r11        # y
    movq    %r9,  %r10        # tmp

    # ---- Step 0: Zero out y (n doubles) ----
    xorq    %rcx, %rcx
    vzeroall                       # Zero all YMM/XMM registers
    movq    %r13, %rax
    shrq    $2, %rax
    je      zero_tail
zero_loop:
    vmovapd %ymm0, (%r11,%rcx,8)
    addq    $4, %rcx
    decq    %rax
    jne     zero_loop
zero_tail:
    movq    %r13, %rax
    subq    %rcx, %rax
    je      zero_done
zero_tail_loop:
    vmovsd  %xmm0, (%r11,%rcx,8)
    addq    $1, %rcx
    decq    %rax
    jne     zero_tail_loop
zero_done:

    # ---- Step 1: tmp = A * x ----
    xorq    %rbx, %rbx
    testq   %r12, %r12
    je      step1_done

step1_outer:
    movq    %r13, %rax
    imulq   %rbx, %rax
    leaq    (%r14,%rax,8), %r8

    xorq    %rcx, %rcx
    vzeroall
    xorps   %xmm2, %xmm2    # scalar tail sum (zeroed)

    movq    %r13, %rax
    shrq    $2, %rax
    je      step1_tail

step1_vec:
    vmovupd (%r15,%rcx,8), %ymm3
    vmovupd (%r8,%rcx,8), %ymm4
    vmulupd %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $4, %rcx
    decq    %rax
    jne     step1_vec

step1_tail:
    movq    %r13, %rax
    subq    %rcx, %rax
    je      step1_reduce

step1_tail_loop:
    vmovsd  (%r15,%rcx,8), %xmm3
    vmovsd  (%r8,%rcx,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    addq    $1, %rcx
    decq    %rax
    jne     step1_tail_loop

step1_reduce:
    # Reduce ymm0: [a,b,c,d] -> sum
    vextractf128 $1, %ymm0, %xmm3
    vaddpd   %xmm3, %xmm0, %xmm0
    vshufpd  $5, %xmm0, %xmm0, %xmm3
    vaddpd   %xmm3, %xmm0, %xmm0
    # xmm0[0] = a+b+c+d
    # Add scalar tail sum
    vaddsd   %xmm2, %xmm0, %xmm0

    vmovsd  %xmm0, (%r10,%rbx,8)
    incq    %rbx
    cmpq    %r12, %rbx
    jl      step1_outer

step1_done:

    # ---- Step 2: y += tmp[i] * A[i] for each i ----
    xorq    %rbx, %rbx
    testq   %r12, %r12
    je      epilogue

step2_outer:
    vmovsd  (%r10,%rbx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    movq    %r13, %rax
    imulq   %rbx, %rax
    leaq    (%r14,%rax,8), %r8

    xorq    %rcx, %rcx
    movq    %r13, %rax
    shrq    $2, %rax
    je      step2_tail

step2_vec:
    vmovupd (%r8,%rcx,8), %ymm1
    vmulupd %ymm1, %ymm0, %ymm1
    vaddpd  (%r11,%rcx,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r11,%rcx,8)
    addq    $4, %rcx
    decq    %rax
    jne     step2_vec

step2_tail:
    movq    %r13, %rax
    subq    %rcx, %rax
    je      step2_next_i

step2_tail_loop:
    vmovsd  (%r8,%rcx,8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm1
    vaddsd  (%r11,%rcx,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r11,%rcx,8)
    addq    $1, %rcx
    decq    %rax
    jne     step2_tail_loop

step2_next_i:
    incq    %rbx
    cmpq    %r12, %rbx
    jl      step2_outer

epilogue:
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
