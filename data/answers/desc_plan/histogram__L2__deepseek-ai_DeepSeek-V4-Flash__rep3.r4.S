    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    movq    %rsi, %r12              # data pointer
    movq    %rcx, %r13              # hist pointer

    # Save n for later use
    movq    %rdi, %r14

    # If n < 4, go directly to scalar loop
    cmpq    $4, %rdi
    jl      .Lscalar_tail

    # Process in chunks of 4 with vector loop
    movq    %rdi, %r15
    shrq    $2, %r15                # number of 4-element chunks

.Lvector_loop:
    # Load 4 indices (64-bit each) from data
    vmovdqu (%r12), %ymm0           # ymm0 = [d0, d1, d2, d3] (64-bit each)

    # Extract each index and do histogram update
    vpextrq $0, %xmm0, %rax
    movq    (%r13,%rax,8), %rbx
    incq    %rbx
    movq    %rbx, (%r13,%rax,8)

    vpextrq $1, %xmm0, %rax
    movq    (%r13,%rax,8), %rbx
    incq    %rbx
    movq    %rbx, (%r13,%rax,8)

    vextracti128 $1, %ymm0, %xmm1
    vpextrq $0, %xmm1, %rax
    movq    (%r13,%rax,8), %rbx
    incq    %rbx
    movq    %rbx, (%r13,%rax,8)

    vpextrq $1, %xmm1, %rax
    movq    (%r13,%rax,8), %rbx
    incq    %rbx
    movq    %rbx, (%r13,%rax,8)

    addq    $32, %r12               # advance 4 elements
    decq    %r15
    jnz     .Lvector_loop

.Lscalar_tail:
    # Handle remaining 0-3 elements
    movq    %r14, %rax
    andq    $3, %rax
    jz      .Ldone

    movq    %rax, %r15              # remaining count

.Lscalar_loop:
    movq    (%r12), %rax            # load index
    movq    (%r13,%rax,8), %rbx     # load current count
    incq    %rbx                    # increment
    movq    %rbx, (%r13,%rax,8)     # store back
    addq    $8, %r12
    decq    %r15
    jnz     .Lscalar_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size histogram, .-histogram
