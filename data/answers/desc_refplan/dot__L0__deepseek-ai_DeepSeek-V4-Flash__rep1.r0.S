.globl dot
.type dot, @function
dot:
    push   %rbp
    mov    %rsp, %rbp

    xor    %rax, %rax          # clear rax (will hold n & -4)
    mov    %rdi, %r11          # r11 = n (save copy)
    and    $-4, %rax           # rax = n & ~3 => number of elements in vector loop
    mov    %rax, %r8           # r8 = rax (vector count)

    vxorpd %ymm0, %ymm0, %ymm0 # accumulator = 0.0

    # Vector loop: i = 0; i < r8; i += 4
    xor    %rcx, %rcx          # i = 0
.Lvec:
    cmpq   %r8, %rcx
    jge    .Lreduce
    vmovupd (%rsi,%rcx,8), %ymm1   # load x[i..i+3]
    vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1 # multiply by y[i..i+3]
    vaddpd  %ymm1, %ymm0, %ymm0    # accumulate
    addq    $4, %rcx
    jmp    .Lvec

.Lreduce:
    # Reduce 4 lanes to scalar
    vextractf128 $1, %ymm0, %xmm1  # upper 128 bits -> xmm1
    vaddpd  %xmm1, %xmm0, %xmm0    # lower + upper (still two lanes)
    vunpckhpd %xmm0, %xmm0, %xmm1  # duplicate upper lane
    vaddsd  %xmm1, %xmm0, %xmm0    # add lanes -> scalar in low

    # Scalar tail: i = r8; i < n; i++
    mov    %r8, %rcx
.Lscalar:
    cmpq   %r11, %rcx
    jge    .Ldone
    movsd  (%rsi,%rcx,8), %xmm1    # load x[i]
    mulsd  (%rdx,%rcx,8), %xmm1    # multiply by y[i]
    addsd  %xmm1, %xmm0            # accumulate scalar
    incq   %rcx
    jmp    .Lscalar

.Ldone:
    vzeroupper
    pop    %rbp
    ret
.size dot, .-dot
