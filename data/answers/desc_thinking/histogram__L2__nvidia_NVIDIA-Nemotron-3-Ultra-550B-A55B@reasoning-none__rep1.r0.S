.section .text
.global histogram
.type histogram, @function
histogram:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    movq    %rdi, %r15        # n
    movq    %rsi, %r14        # data
    movq    %rdx, %r13        # nbins
    movq    %rcx, %r12        # hist

    # Initialize histogram to zero
    testq   %r13, %r13
    jle     .Ldone_init       # nbins <= 0 (should not happen per constraints)
    xorl    %eax, %eax
    movq    %r12, %rdi
    movq    %r13, %rcx
    rep stosq                 # Zero hist[0..nbins-1]

.Ldone_init:
    # Main loop: process 8 elements per iteration using AVX2
    movq    %r15, %rax
    shrq    $3, %rax          # n / 8
    testq   %rax, %rax
    je      .Lscalar_loop

    # Vectorized loop
    vxorps  %ymm0, %ymm0, %ymm0   # Zero vector for vpcmpeqd
    movq    %r14, %rdi            # data pointer
    movq    %r15, %rcx            # n
    andq    $-8, %rcx             # Round down to multiple of 8
    shrq    $3, %rcx              # Loop count = n/8

.Lvector_loop:
    # Load 8 indices from data
    vmovdqu (%rdi), %ymm1
    addq    $32, %rdi             # Advance data pointer by 8 * 8 bytes

    # Process each of the 8 indices with scalar code
    # Since indices are scattered, vectorized histogram is complex.
    # We extract each index and increment hist[index].
    vmovq   %xmm1, %rax           # Extract lane 0
    incl    (%r12,%rax,8)
    vpextrq $1, %xmm1, %rax       # Extract lane 1
    incl    (%r12,%rax,8)
    vpextrq $2, %xmm1, %rax       # Extract lane 2
    incl    (%r12,%rax,8)
    vpextrq $3, %xmm1, %rax       # Extract lane 3
    incl    (%r12,%rax,8)
    vextracti128 $1, %ymm1, %xmm1 # Move high 128 bits to xmm1
    vmovq   %xmm1, %rax           # Extract lane 4
    incl    (%r12,%rax,8)
    vpextrq $1, %xmm1, %rax       # Extract lane 5
    incl    (%r12,%rax,8)
    vpextrq $2, %xmm1, %rax       # Extract lane 6
    incl    (%r12,%rax,8)
    vpextrq $3, %xmm1, %rax       # Extract lane 7
    incl    (%r12,%rax,8)

    decq    %rcx
    jne     .Lvector_loop

    # Process remaining elements (n % 8)
    movq    %r15, %rcx
    andq    $7, %rcx
    testq   %rcx, %rcx
    je      .Ldone

.Lscalar_loop:
    movq    (%r14), %rax
    incl    (%r12,%rax,8)
    addq    $8, %r14
    decq    %rcx
    jne     .Lscalar_loop

.Ldone:
    # Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size histogram, .-histogram
