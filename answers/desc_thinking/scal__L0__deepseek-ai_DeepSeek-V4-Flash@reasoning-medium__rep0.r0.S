    .text
    .globl scal
    .type scal, @function
scal:
    # rdi = n, xmm0 = a, rsi = x
    # If n < 4, skip vectorized loop
    cmpq    $4, %rdi
    jl      .Lscalar_loop

    # Process 4 doubles at a time using AVX
    # rdx = n & ~3  (multiple of 4)
    movq    %rdi, %rdx
    andq    $-4, %rdx
    # Convert to byte offset for the last vector element: *8
    shlq    $3, %rdx

    # Broadcast a to all lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    xorl    %ecx, %ecx          # byte offset for vector loop
.Lvector_loop:
    vmovupd (%rsi,%rcx,1), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rcx,1)
    addq    $32, %rcx
    cmpq    %rcx, %rdx
    jne     .Lvector_loop

    # Scalar tail: process remaining 0-3 elements
    movq    %rcx, %r9
    shrq    $3, %r9             # element index = (n & ~3)
    jmp     .Lscalar_tail

.Lscalar_loop:
    xorl    %r9d, %r9d          # start from index 0

.Lscalar_tail:
    cmpq    %rdi, %r9
    jge     .Ldone
    movsd   (%rsi,%r9,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi,%r9,8)
    incq    %r9
    jmp     .Lscalar_tail

.Ldone:
    vzeroupper
    ret
    .size scal, .-scal
