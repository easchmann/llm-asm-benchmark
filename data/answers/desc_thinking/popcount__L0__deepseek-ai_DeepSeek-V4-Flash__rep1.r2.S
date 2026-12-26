    .text
    .globl popcount
    .type popcount, @function

popcount:
    push    %rbx                    # preserve callee-saved register
    xor     %ecx, %ecx              # i = 0
    mov     %rdi, %r8               # copy n

    # Handle 4 at a time with AVX2 (vectorized loop for multiples of 4)
    mov     $4, %r9
    cmp     %r9, %r8
    jl      .scalar_loop_start

    mov     %r8, %rax
    and     $-4, %rax               # rax = largest multiple of 4 <= n
    mov     %rax, %r9               # r9 = element count for vector loop

    xor     %r10d, %r10d            # vector index

.vector_loop:
    # Load 4 elements
    vmovdqu (%rsi, %r10, 8), %ymm0   # ymm0 = a[i..i+3]

    # Count bits in each 64-bit lane using popcnt
    vmovdqa %ymm0, %ymm1
    vextracti128 $1, %ymm1, %xmm2   # upper 2 elements
    vmovq   %xmm1, %rax
    popcnt  %rax, %rax
    mov     %rax, (%rdx, %r10, 8)
    vpextrq $1, %xmm1, %rax
    popcnt  %rax, %rax
    mov     %rax, 8(%rdx, %r10, 8)
    vmovq   %xmm2, %rax
    popcnt  %rax, %rax
    mov     %rax, 16(%rdx, %r10, 8)
    vpextrq $1, %xmm2, %rax
    popcnt  %rax, %rax
    mov     %rax, 24(%rdx, %r10, 8)

    add     $4, %r10
    cmp     %r9, %r10
    jne     .vector_loop

    # Set i to processed count
    mov     %r9, %rcx

.scalar_loop_start:
    # rcx = i (already set if we came from vector loop, or 0 from init)
.scalar_loop:
    cmp     %r8, %rcx
    jge     .done

    mov     (%rsi, %rcx, 8), %rax    # load a[i]
    xor     %r11d, %r11d             # c = 0
.count_loop:
    test    %rax, %rax
    jz      .store_count
    lea     -1(%rax), %rbx
    and     %rbx, %rax
    inc     %r11d
    jmp     .count_loop

.store_count:
    mov     %r11, (%rdx, %rcx, 8)    # counts[i] = c
    inc     %rcx
    jmp     .scalar_loop

.done:
    vzeroupper
    pop     %rbx                    # restore callee-saved register
    ret
.size popcount, .-popcount
