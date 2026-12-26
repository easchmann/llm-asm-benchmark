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

    # Move arguments to preserved registers
    movq %rdi, %r12          # r12 = n
    movq %rsi, %r13          # r13 = sorted base
    movq %rcx, %r14          # r14 = keys base
    movq %r8, %r15           # r15 = idx base
    movq %rdx, %r11          # r11 = q (outer loop count)

    # Outer loop over keys
    xorl %ebx, %ebx          # t = 0
.Louter_loop:
    cmpq %r11, %rbx
    jge .Ldone

    # Load key[t]
    movq (%r14,%rbx,8), %r10   # r10 = key

    # Binary search: [lo, hi)
    xorl %r9d, %r9d           # lo = 0
    movq %r12, %rcx           # hi = n (rcx = hi)

.Lsearch:
    cmpq %rcx, %r9
    jge .Lsearch_done

    # Check if we can do vector step (need at least 8 elements)
    movq %rcx, %rdx
    subq %r9, %rdx            # rdx = hi - lo
    cmpq $8, %rdx
    jl .Lscalar_search

    # Vector step: compare 8 elements starting at mid
    # mid = lo + (hi-lo)/2, aligned to multiple of 8 for simplicity
    movq %r9, %rax
    addq %rcx, %rax
    shrq %rax                 # rax = (lo+hi)/2
    andq $-8, %rax            # align down to 8-multiple
    movq %rax, %rsi           # rsi = mid (aligned)

    # Load 8 elements from sorted[mid..mid+7]
    vmovdqu (%r13,%rsi,8), %ymm0

    # Broadcast key
    vpbroadcastq %r10, %ymm1

    # Compare: ymm2 = (ymm0 >= ymm1) ? all-ones : 0
    # We need element >= key, so compare: sorted[i] >= key
    # Use: key >= element? invert → element >= key
    vpcmpgtq %ymm0, %ymm1, %ymm2   # key > element
    vpcmpeqq %ymm2, %ymm2, %ymm3   # all-ones (for inversion)
    vpxor %ymm2, %ymm3, %ymm2      # invert -> element >= key

    # Extract sign mask
    vpmovmskb %ymm2, %eax
    tzcntl %eax, %eax         # first set bit position (0-7)

    # If mask == 0, all elements < key, advance lo
    testl %eax, %eax
    jz .Lvector_all_less

    # Found position p: lower bound = mid + p
    addq %rax, %rsi
    movq %rsi, %r9            # lo = mid + p
    jmp .Lsearch_done

.Lvector_all_less:
    leaq 8(%rsi), %r9         # lo = mid + 8
    jmp .Lsearch

.Lscalar_search:
    # Scalar binary search step
    movq %r9, %rax
    addq %rcx, %rax
    shrq %rax                 # mid = (lo+hi)/2
    movq (%r13,%rax,8), %rdx  # sorted[mid]
    cmpq %rdx, %r10           # compare key and sorted[mid]
    jle .Lscalar_hi
    leaq 1(%rax), %r9         # lo = mid + 1
    jmp .Lsearch
.Lscalar_hi:
    movq %rax, %rcx           # hi = mid
    jmp .Lsearch

.Lsearch_done:
    # store result idx[t] = lo
    movq %r9, (%r15,%rbx,8)

    # next key
    incq %rbx
    jmp .Louter_loop

.Ldone:
    # restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size lower_bound, .-lower_bound
