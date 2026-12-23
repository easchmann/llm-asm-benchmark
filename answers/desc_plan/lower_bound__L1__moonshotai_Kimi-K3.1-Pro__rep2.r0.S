    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    # Process four independent queries at a time when possible.
    cmpq $4, %rdx
    jl .Lremainder

    # YMM8 = {1, 1, 1, 1} (64-bit lanes).
    vpcmpeqd %ymm8, %ymm8, %ymm8
    vpsrlq $63, %ymm8, %ymm8

.Lvector_queries:
    vmovdqu (%rcx), %ymm0             # Four keys.
    vpxor %ymm1, %ymm1, %ymm1         # lo = 0 in every lane.
    vmovq %rdi, %xmm2
    vpbroadcastq %xmm2, %ymm2         # hi = n in every lane.

.Lvector_search:
    # active = hi > lo. Inactive lanes already contain their answer.
    vpcmpgtq %ymm1, %ymm2, %ymm3
    vptest %ymm3, %ymm3
    jz .Lvector_store

    # mid = lo + ((hi - lo) >> 1).
    vpsubq %ymm1, %ymm2, %ymm4
    vpsrlq $1, %ymm4, %ymm4
    vpaddq %ymm1, %ymm4, %ymm4

    # Gather sorted[mid] only for active lanes. VPGATHERQQ consumes
    # its mask, so retain the original active mask in YMM3.
    vmovdqa %ymm3, %ymm6
    vpxor %ymm5, %ymm5, %ymm5
    vpgatherqq %ymm6, (%rsi,%ymm4,8), %ymm5

    # right = active && (key > sorted[mid]), using signed comparisons.
    vpcmpgtq %ymm5, %ymm0, %ymm6
    vpand %ymm3, %ymm6, %ymm6

    # In right-moving lanes, lo = mid + 1; all other lanes retain lo.
    vpaddq %ymm8, %ymm4, %ymm7
    vpxor %ymm1, %ymm7, %ymm5
    vpand %ymm6, %ymm5, %ymm5
    vpxor %ymm5, %ymm1, %ymm1

    # Since right is a subset of active, active XOR right selects
    # precisely the active lanes that move hi left.
    vpxor %ymm6, %ymm3, %ymm6

    # In those lanes, hi = mid; inactive and right-moving lanes retain hi.
    vpxor %ymm2, %ymm4, %ymm5
    vpand %ymm6, %ymm5, %ymm5
    vpxor %ymm5, %ymm2, %ymm2

    jmp .Lvector_search

.Lvector_store:
    vmovdqu %ymm1, (%r8)
    addq $32, %rcx
    addq $32, %r8
    subq $4, %rdx
    cmpq $4, %rdx
    jge .Lvector_queries

.Lremainder:
    testq %rdx, %rdx
    jz .Lreturn

.Lscalar_query:
    movq (%rcx), %r9                  # key
    xorl %r10d, %r10d                 # lo = 0
    movq %rdi, %r11                   # hi = n

.Lscalar_search:
    cmpq %r11, %r10
    je .Lscalar_store

    movq %r11, %rax
    subq %r10, %rax
    shrq $1, %rax
    addq %r10, %rax                   # mid = lo + ((hi - lo) >> 1)

    # Compare sorted[mid] with key as signed longs.
    cmpq %r9, (%rsi,%rax,8)
    jge .Lscalar_move_hi

    leaq 1(%rax), %r10                # sorted[mid] < key: lo = mid + 1
    jmp .Lscalar_search

.Lscalar_move_hi:
    movq %rax, %r11                   # sorted[mid] >= key: hi = mid
    jmp .Lscalar_search

.Lscalar_store:
    movq %r10, (%r8)
    addq $8, %rcx
    addq $8, %r8
    decq %rdx
    jnz .Lscalar_query

.Lreturn:
    vzeroupper
    ret

    .size lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
