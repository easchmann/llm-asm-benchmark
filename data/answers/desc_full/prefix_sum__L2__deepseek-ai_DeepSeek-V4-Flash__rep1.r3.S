    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # Inputs:
    #   rdi = n
    #   rsi = a
    #   rdx = out

    xor     %rax, %rax               # running sum = 0

    # If n < 4, use scalar loop
    cmp     $4, %rdi
    jl      .Lscalar_loop

    # Process 4 elements at a time
    vpxor   %xmm0, %xmm0, %xmm0      # vector running sum (broadcast of scalar sum)
    xor     %ecx, %ecx               # i = 0
    mov     %rdi, %r10
    sub     $4, %r10                 # max i such that i+4 <= n

.Lvector_loop:
    cmp     %r10, %rcx
    ja      .Lscalar_tail            # if i > max_i, stop vector loop

    lea     (%rsi,%rcx,8), %r8       # &a[i]
    lea     (%rdx,%rcx,8), %r9       # &out[i]

    vmovdqu (%r8), %ymm1             # load 4 longs from a[i:i+4]
    vpaddq  %ymm0, %ymm1, %ymm2      # partial = running_sum + a[i:i+4]
    vmovdqu %ymm2, (%r9)             # store 4 partial sums

    # Update running sum: add all 4 elements of a[i:i+4] to running sum
    vextracti128 $1, %ymm2, %xmm3    # high 128 bits
    vpaddq   %xmm2, %xmm3, %xmm3     # sum of both halves
    vpshufd  $0xEE, %xmm3, %xmm4     # high 64 bits
    vpaddq   %xmm3, %xmm4, %xmm3     # total sum of 4 elements
    vpbroadcastq %xmm3, %ymm0        # broadcast total to all positions

    add     $4, %rcx
    jmp     .Lvector_loop

.Lscalar_tail:
    # Extract the running sum from the vector accumulator
    vmovq   %xmm0, %rax

.Lscalar_loop:
    cmp     %rdi, %rcx
    jge     .Ldone
    mov     (%rsi,%rcx,8), %r8
    add     %r8, %rax
    mov     %rax, (%rdx,%rcx,8)
    inc     %rcx
    jmp     .Lscalar_loop

.Ldone:
    ret
    .size prefix_sum, .-prefix_sum
