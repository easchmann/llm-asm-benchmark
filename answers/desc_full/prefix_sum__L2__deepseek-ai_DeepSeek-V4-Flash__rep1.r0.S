    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # Inputs:
    #   rdi = n
    #   rsi = a
    #   rdx = out

    xor     %rax, %rax               # running sum = 0

    # If n < 8, fall back to scalar loop
    cmp     $8, %rdi
    jl      .Lscalar

    # Vectorized loop for n >= 8
    vpxor   %xmm0, %xmm0, %xmm0      # acc_vec = 0
    xor     %ecx, %ecx               # i = 0

.Lvector_loop:
    cmp     %rdi, %rcx
    jge     .Lvector_done
    lea     (%rsi,%rcx,8), %r8       # &a[i]
    lea     (%rdx,%rcx,8), %r9       # &out[i]

    vmovdqu (%r8), %ymm1             # load 4 longs from a[i:i+4]

    vpaddq  %ymm0, %ymm1, %ymm2      # partial sums = acc + a[i:i+4]
    vmovdqu %ymm2, (%r9)             # store 4 longs to out[i:i+4]

    # Update running sum: add last element of ymm2 (broadcast)
    vpermq  $0x93, %ymm2, %ymm3      # broadcast the 4th element (index 3)
    vpaddq  %ymm3, %ymm0, %ymm0      # acc = acc + last_element

    add     $4, %rcx
    jmp     .Lvector_loop

.Lvector_done:
    # Handle remaining elements (0..3) in scalar loop
    vmovq   %xmm0, %rax              # get acc value (lowest 64 bits)

    # At this point rcx points to next index after vector loop
    # but since we only support multiples of 4, just fall back for tail
.Lscalar_tail:
    cmp     %rdi, %rcx
    jge     .Ldone
    mov     (%rsi,%rcx,8), %r8
    add     %r8, %rax
    mov     %rax, (%rdx,%rcx,8)
    inc     %rcx
    jmp     .Lscalar_tail

.Lscalar:
    # Scalar loop for all n, because n < 8
    xor     %ecx, %ecx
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
