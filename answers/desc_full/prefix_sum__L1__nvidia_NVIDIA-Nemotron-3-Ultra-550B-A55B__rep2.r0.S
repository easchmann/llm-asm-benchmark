.section .text
.globl prefix_sum
.type prefix_sum, @function
.p2align 4
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    mov     rcx, rdi            # rcx = n
    shr     rcx, 2              # rcx = n / 4 (vector count)
    xor     rax, rax            # running sum = 0

    test    rcx, rcx
    jz      .Lremainder         # skip vector loop if n < 4

.Lvector_loop:
    vmovdqu ymm0, [rsi]         # load 4 elements (unaligned)
    # inclusive prefix sum within the vector
    vpsrldq ymm1, ymm0, 8
    vpaddq  ymm0, ymm0, ymm1
    vpsrldq ymm1, ymm0, 16
    vpaddq  ymm0, ymm0, ymm1
    # add running sum to all lanes
    vpbroadcastq ymm1, rax
    vpaddq  ymm0, ymm0, ymm1
    # store result
    vmovdqu [rdx], ymm0
    # extract last element (lane 3) to update running sum
    vextracti128 xmm1, ymm0, 1
    vpextrq      rax, xmm1, 1
    # advance pointers
    add     rsi, 32
    add     rdx, 32
    dec     rcx
    jnz     .Lvector_loop

.Lremainder:
    and     rdi, 3              # rdi = n % 4
    jz      .Ldone

.Lscalar_loop:
    mov     r8, [rsi]           # load next element
    add     rax, r8             # running sum += element
    mov     [rdx], rax          # store prefix sum
    add     rsi, 8
    add     rdx, 8
    dec     rdi
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper                  # clean upper YMM state
    ret

.size prefix_sum, .-prefix_sum
