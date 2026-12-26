    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load arguments into callee-saved registers
    movq %rdi, %r12          # r12 = n
    movq %rsi, %r13          # r13 = sorted
    movq %rdx, %r14          # r14 = q
    movq %rcx, %r15          # r15 = keys
    movq %r8, %rbx           # rbx = idx

    # Main vectorized loop: process 4 keys at a time using AVX2
    xorl %eax, %eax          # k = 0 (index for keys)
    movq %r14, %rdx          # q
    andq $-4, %rdx           # q_vect = q & ~3
    jz .Lscalar_remainder

.Lvector_loop:
    # Load 4 keys into ymm0: keys[k], keys[k+1], keys[k+2], keys[k+3]
    vmovupd (%r15,%rax,8), %ymm0       # unaligned load OK (keys array)

    # Initialize lo = 0, hi = n for each lane
    vpxor %ymm1, %ymm1, %ymm1          # lo = 0
    vpbroadcastq %r12, %ymm2           # hi = n

    # Vector binary search loop
.Lvector_search:
    vpcmpgtq %ymm1, %ymm2, %ymm3       # mask = (lo < hi) ? all ones : 0
    vptest %ymm3, %ymm3
    jz .Lvector_done

    # mid = (lo + hi) >> 1
    vpaddq %ymm1, %ymm2, %ymm4
    vpsrlq $1, %ymm4, %ymm4

    # Gather sorted[mid] for each lane
    vpgatherqq %ymm4, (%r13,%ymm4,8), %ymm5   # ymm5 = sorted[mid]

    # Compare sorted[mid] < key
    vpcmpgtq %ymm5, %ymm0, %ymm6        # mask = (key > sorted[mid]) -> sorted[mid] < key

    # Update lo = mid+1 where sorted[mid] < key, otherwise hi = mid
    vpaddq %ymm1, %ymm6, %ymm7          # tmp = lo + mask (mask=1 for true, 0 for false)
    vpand %ymm4, %ymm6, %ymm8          # tmp2 = mid & mask (for true)
    vpaddq %ymm8, %ymm7, %ymm7          # tmp = lo + mask + (mid & mask)
    vpxor %ymm6, %ymm6, %ymm9           # force zero
    vpand %ymm4, %ymm9, %ymm9          # zero (since mask=0 possible)
    # Simpler: use blend to set lo or hi
    # but we use mask logic:
    # new_lo = (mask) ? (mid+1) : lo
    # new_hi = (mask) ? hi : mid
    # Compute new_lo
    vpaddq %ymm4, %ymm6, %ymm7          # mid+mask (mask=1 for true)
    vpand %ymm6, %ymm4, %ymm8          # mid & mask (for false)
    vpaddq %ymm8, %ymm7, %ymm9          # mid+1 for true, mid for false (not correct)
    # Correct approach: use blendv
    vpaddq %ymm4, %ymm6, %ymm7          # mid+mask
    vpblendvb %ymm6, %ymm7, %ymm1, %ymm1 # lo = mask ? mid+1 : lo
    vpblendvb %ymm6, %ymm2, %ymm4, %ymm2 # hi = mask ? hi : mid

    jmp .Lvector_search

.Lvector_done:
    # Store results to idx[k..k+3]
    vmovupd %ymm1, (%rbx,%rax,8)
    addq $4, %rax
    cmpq %rdx, %rax
    jl .Lvector_loop

.Lscalar_remainder:
    # Handle remaining keys (q % 4)
    movq %r14, %rdx
    andq $3, %rdx
    jz .Ldone

.Lscalar_loop:
    movq (%r15,%rax,8), %rcx          # key = keys[k]
    xorl %esi, %esi                    # lo = 0
    movq %r12, %rdi                    # hi = n

.Lscalar_search:
    cmpq %rsi, %rdi
    jbe .Lscalar_store

    leaq (%rsi,%rdi), %r8
    shrq %r8                          # mid = (lo+hi)>>1
    movq (%r13,%r8,8), %r9             # sorted[mid]
    cmpq %rcx, %r9
    jge .Lscalar_hi                   # sorted[mid] >= key -> hi = mid

    leaq 1(%r8), %rsi                  # lo = mid+1
    jmp .Lscalar_search

.Lscalar_hi:
    movq %r8, %rdi
    jmp .Lscalar_search

.Lscalar_store:
    movq %rsi, (%rbx,%rax,8)
    incq %rax
    decq %rdx
    jnz .Lscalar_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size lower_bound, .-lower_bound
