.section .text
.global trmv
.type trmv, @function

trmv:
    # rdi = n
    # rsi = L (const double*)
    # rdx = x (const double*)
    # rcx = y (double*)

    testq   %rdi, %rdi
    jle     .Ldone

    # Allocate stack for x copy
    imulq   $8, %rdi, %rax
    subq    %rax, %rsp
    andq    $-32, %rsp           # align to 32 bytes

    movq    %rsp, %r8            # r8 = x_copy

    # Copy x to stack using AVX
    xorl    %eax, %eax
.Lcopy_loop:
    cmpq    %rdi, %rax
    jge     .Lcopy_done
    vmovupd (%rdx,%rax,8), %ymm0
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lcopy_loop
.Lcopy_done:

    # Zero y
    xorl    %eax, %eax
.Lzero_loop:
    cmpq    %rdi, %rax
    jge     .Lzero_done
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_loop
.Lzero_done:

    # Main computation: y = L * x
    xorq    %r9, %r9             # r9 = i (row index)
.Louter:
    cmpq    %rdi, %r9
    jge     .Louter_done

    vxorpd  %ymm0, %ymm0, %ymm0  # sum = 0

    xorq    %r10, %r10           # r10 = j (column index)
.Linner:
    cmpq    %r9, %r10
    jg      .Linner_done

    # Check if 4 elements remain
    leaq    3(%r10), %rax
    cmpq    %r9, %rax
    jg      .Linner_scalar

    # Vectorized: 4 elements
    imulq   %rdi, %r9, %rax      # i * n
    addq    %r10, %rax           # i*n + j
    vmovupd (%rsi,%rax,8), %ymm1 # L elements
    vmovupd (%r8,%r10,8), %ymm2  # x elements
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r10
    jmp     .Linner

.Linner_scalar:
    # Scalar: 1 element
    imulq   %rdi, %r9, %rax
    addq    %r10, %rax
    vmovsd  (%rsi,%rax,8), %xmm1
    vmovsd  (%r8,%r10,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %r10
    jmp     .Linner

.Linner_done:
    # Horizontal sum of %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%r9,8)

    addq    $1, %r9
    jmp     .Louter

.Louter_done:
    # Restore stack
    imulq   $8, %rdi, %rax
    addq    %rax, %rsp

.Ldone:
    ret

.size trmv, .-trmv
