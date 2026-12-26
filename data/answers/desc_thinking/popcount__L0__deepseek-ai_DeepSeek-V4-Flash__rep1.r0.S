    .text
    .globl popcount
    .type popcount, @function

popcount:
    # rdi = n
    # rsi = a
    # rdx = counts

    xor     %ecx, %ecx              # i = 0
    mov     %rdi, %r8               # copy n

    # Handle 4 at a time with AVX2
    mov     $4, %r9
    cmp     %r9, %r8
    jl      .scalar_loop

    vpxor   %ymm0, %ymm0, %ymm0     # zero accumulator

    # We'll process in chunks of 4
    mov     %r8, %rax
    shr     $2, %rax                # number of 4-element groups
    shl     $2, %rax
    mov     %rax, %rcx              # elements processed in vector loop

    xor     %r10d, %r10d            # vector index in elements

.vector_loop:
    vmovdqu (%rsi, %r10, 8), %ymm1  # load 4 elements

    vmovdqa %ymm1, %ymm2
    vpsrlq  $1, %ymm2, %ymm2
    vpand   %ymm2, %ymm1, %ymm1     # v &= v-1  (first iteration)

    vmovdqa %ymm1, %ymm3
    vpsrlq  $1, %ymm3, %ymm3
    vpand   %ymm3, %ymm1, %ymm1

    vmovdqa %ymm1, %ymm4
    vpsrlq  $1, %ymm4, %ymm4
    vpand   %ymm4, %ymm1, %ymm1

    vmovdqa %ymm1, %ymm5
    vpsrlq  $1, %ymm5, %ymm5
    vpand   %ymm5, %ymm1, %ymm1

    vmovdqa %ymm1, %ymm6
    vpsrlq  $1, %ymm6, %ymm6
    vpand   %ymm6, %ymm1, %ymm1

    vmovdqa %ymm1, %ymm7
    vpsrlq  $1, %ymm7, %ymm7
    vpand   %ymm7, %ymm1, %ymm1

    # After 6 iterations, we do a naive count using popcnt after zeroing
    vpxor   %ymm2, %ymm2, %ymm2
    vpsadbw %ymm2, %ymm1, %ymm1    # not useful for 64-bit

    # Simpler: just use scalar popcnt per element
    vmovdqa %ymm1, %ymm2
    vmovq   %xmm2, %rax
    popcnt  %rax, %rax
    mov     %rax, (%rdx, %r10, 8)
    vpextrq $1, %xmm2, %rax
    popcnt  %rax, %rax
    mov     %rax, 8(%rdx, %r10, 8)
    vpextrq $2, %xmm2, %rax
    popcnt  %rax, %rax
    mov     %rax, 16(%rdx, %r10, 8)
    vpextrq $3, %xmm2, %rax
    popcnt  %rax, %rax
    mov     %rax, 24(%rdx, %r10, 8)

    add     $4, %r10
    cmp     %rcx, %r10
    jne     .vector_loop

    # Set i to processed count
    mov     %rcx, %rcx
    jmp     .check_remainder

.scalar_loop:
    # i already set via rcx in scalar path
    mov     %r8, %rcx   # n if starting directly
    xor     %r10d, %r10d

.check_remainder:
    cmp     %r8, %r10
    jge     .done

.scalar_one:
    mov     (%rsi, %r10, 8), %rax
    xor     %ecx, %ecx
.count_loop:
    test    %rax, %rax
    jz      .store_count
    lea     -1(%rax), %rdx
    and     %rdx, %rax
    inc     %ecx
    jmp     .count_loop
.store_count:
    mov     %rcx, (%rdx, %r10, 8)
    inc     %r10
    cmp     %r8, %r10
    jl      .scalar_one

.done:
    vzeroupper
    ret
.size popcount, .-popcount
