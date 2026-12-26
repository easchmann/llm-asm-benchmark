    .text
    .globl jacobi1d
    .type jacobi1d, @function

    .section .rodata
    .align 32
.Lthree:
    .double 3.0, 3.0, 3.0, 3.0   # four double constants for AVX

    .text

jacobi1d:
    # tsteps in %rdi, n in %rsi, A in %rdx, B in %rcx
    addq    %rdi, %rdi          # rdi = 2 * tsteps  (number of half-steps)
    vbroadcastsd .Lthree(%rip), %ymm2   # all lanes = 3.0

    # r8 = 1 + ((n - 2) & -4)   -> end of vector loop (exclusive)
    leaq    -2(%rsi), %rax      # n - 2
    andq    $-4, %rax           # round down to multiple of 4
    incq    %rax                # +1
    movq    %rax, %r8

    # r9 = n - 1 (end of scalar loop, exclusive)
    leaq    -1(%rsi), %r9

.Lstep_loop:
    testq   %rdi, %rdi
    jz      .Ldone

    # vector part: i = 1; while i < r8, i += 4
    movq    $1, %rax
    cmpq    %r8, %rax
    jge     .Lscalar_start

.Lvector_loop:
    # load src[i-1..i+2], src[i..i+3], src[i+1..i+4]
    leaq    -8(%rdx,%rax,8), %r10   # &src[i-1]
    vmovupd (%r10), %ymm0           # [i-1, i, i+1, i+2]
    vmovupd (%rdx,%rax,8), %ymm1    # [i, i+1, i+2, i+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%rdx,%rax,8), %ymm1   # [i+1, i+2, i+3, i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vdivpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)

    addq    $4, %rax
    cmpq    %r8, %rax
    jl      .Lvector_loop

.Lscalar_start:
    # scalar part: i from %rax to n-2 (inclusive)
.Lscalar_loop:
    cmpq    %r9, %rax
    jge     .Lswap_and_continue
    movsd   -8(%rdx,%rax,8), %xmm0
    addsd   (%rdx,%rax,8), %xmm0
    addsd   8(%rdx,%rax,8), %xmm0
    divsd   %xmm2, %xmm0
    movsd   %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lscalar_loop

.Lswap_and_continue:
    # swap rdx and rcx (source/dest)
    xchgq   %rdx, %rcx
    decq    %rdi
    jmp     .Lstep_loop

.Ldone:
    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d
