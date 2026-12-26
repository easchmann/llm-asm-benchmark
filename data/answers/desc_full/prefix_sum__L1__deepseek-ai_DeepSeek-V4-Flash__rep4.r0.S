    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    test    %rdi, %rdi
    jle     .Ldone                      # if n <= 0, nothing to do

    # Save non-volatile registers
    push    %rbx
    push    %rbp
    push    %r12

    xor     %eax, %eax                  # s = 0

    # We'll process 4 longs (32 bytes) at a time if possible
    mov     %rdi, %rcx                  # rcx = n
    shr     $2, %rcx                    # number of full 4-element groups
    je      .Lscalar                    # if no groups, go scalar

    vpxor   %ymm0, %ymm0, %ymm0         # zero vector for running 4-way sum
    xor     %r8, %r8                    # index = 0

.Lvector_loop:
    vmovdqu (%rsi, %r8, 8), %ymm1       # load 4 longs from a
    vpaddq  %ymm1, %ymm0, %ymm0         # accumulate running sum (4-wide)
    vmovdqu %ymm0, (%rdx, %r8, 8)       # store 4 sums to out
    add     $4, %r8
    dec     %rcx
    jnz     .Lvector_loop

    # Extract the scalar sum from the vector (same value in all lanes)
    vmovq   %xmm0, %rax                 # low 64 bits -> s
    vmpsadbw %ymm0, %ymm0, %ymm0        # not used; instead use scalar sum:
    # Better: use vextracti128 + vpaddq to collapse
    vpermq  $0x08, %ymm0, %ymm0         # shuffle so lane0 has lane0+lane1
    # Now we have partial sums in two lanes; collapse further
    vperm2i128 $0x08, %ymm0, %ymm0, %ymm1   # copy upper half
    vpaddq  %ymm1, %ymm0, %ymm0         # combine
    vmovq   %xmm0, %rax                 # now scalar sum in rax

    cmp     %rdi, %r8                   # if we did all elements
    je      .Lfinish

.Lscalar:
    # r8 = current index
    # handle remaining 0 to 3 elements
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
