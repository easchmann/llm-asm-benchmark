    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    test    %rdi, %rdi
    jle     .Ldone

    # Save non-volatile registers
    push    %rbx
    push    %rbp
    push    %r12

    xor     %eax, %eax                  # s = 0

    # Process 4 longs (32 bytes) at a time if possible
    mov     %rdi, %rcx
    shr     $2, %rcx                    # number of full 4-element groups
    je      .Lscalar

    vpxor   %ymm0, %ymm0, %ymm0         # zero vector for running 4-way sum
    xor     %r8, %r8                    # index = 0

.Lvector_loop:
    vmovdqu (%rsi, %r8, 8), %ymm1       # load 4 longs from a
    vpaddq  %ymm1, %ymm0, %ymm0         # accumulate running sum (4-wide)
    vmovdqu %ymm0, (%rdx, %r8, 8)       # store 4 sums to out
    add     $4, %r8
    dec     %rcx
    jnz     .Lvector_loop

    # Collapse 4-lane vector to a scalar sum
    vextracti128 $1, %ymm0, %xmm1       # upper 128 bits -> xmm1
    vpaddq  %xmm1, %xmm0, %xmm0         # combine low and high 64-bit lanes
    vmovq   %xmm0, %rax                 # low 64 bits -> partial sum
    vpextrq $1, %xmm0, %r10             # high 64 bits -> partial sum
    add     %r10, %rax                  # total scalar sum

    cmp     %rdi, %r8
    je      .Lfinish

.Lscalar:
    # Handle remaining 0 to 3 elements
    mov     %r8, %rcx
    mov     %rdi, %r9
    sub     %r8, %r9                    # remaining count
    lea     (%rsi, %r8, 8), %r10
    lea     (%rdx, %r8, 8), %r11

.Lscalar_loop:
    mov     (%r10), %r12
    add     %r12, %rax
    mov     %rax, (%r11)
    add     $8, %r10
    add     $8, %r11
    dec     %r9
    jnz     .Lscalar_loop

.Lfinish:
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.Ldone:
    ret
    .size prefix_sum, .-prefix_sum
