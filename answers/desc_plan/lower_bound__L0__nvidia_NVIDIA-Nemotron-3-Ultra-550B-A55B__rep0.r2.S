.section .rodata
.align 32
.Lones:
    .quad 1, 1, 1, 1
.Lall_ones:
    .quad -1, -1, -1, -1

.text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments to callee-saved registers
    movq %rdi, %r12          # n
    movq %rsi, %r13          # sorted
    movq %rdx, %rbp          # q (temporary)
    movq %rcx, %r14          # keys
    movq %r8,  %r15          # idx

    # Compute q_vec*4 (in RBP) and q_rem (in R11)
    movq %rbp, %rax          # q
    xorq %rdx, %rdx
    movq $4, %rcx
    divq %rcx                # RAX = q/4, RDX = q%4
    salq $2, %rax            # RAX = (q/4)*4 = q_vec*4
    movq %rax, %rbp          # RBP = q_vec*4 (limit for RBX)
    movq %rdx, %r11          # R11 = q_rem

    # Load vector constants
    vmovdqa .Lones(%rip), %ymm14     # four 1s
    vmovdqa .Lall_ones(%rip), %ymm15 # four -1s (all bits set)

    # Vectorized loop over chunks of 4 keys
    xorq %rbx, %rbx                  # RBX = 0 (chunk index * 4)
    testq %rbp, %rbp
    jz .Lscalar_loop

.Lvector_loop:
    # Load 4 keys
    vmovdqu (%r14,%rbx,8), %ymm0     # keys[RBX*4 .. RBX*4+3]
    # Initialize lo = 0, hi = n
    vxorps %ymm1, %ymm1, %ymm1       # YMM1 = lo = 0
    vpbroadcastq %r12, %ymm2         # YMM2 = hi = n (broadcast)

.Linner_loop:
    # mask = (hi > lo)
    vpcmpgtq %ymm1, %ymm2, %ymm3     # YMM3 = (hi > lo) ? -1 : 0
    vmovmskpd %ymm3, %eax            # Extract sign bits (one per lane)
    testl %eax, %eax
    jz .Linner_done                  # All lanes finished

    # mid = lo + (hi - lo) / 2
    vpsubq %ymm1, %ymm2, %ymm4       # YMM4 = hi - lo
    vpsrlq $1, %ymm4, %ymm4          # YMM4 = (hi - lo) >> 1
    vpaddq %ymm4, %ymm1, %ymm4       # YMM4 = mid

    # Gather sorted[mid] using YMM3 as mask (active lanes where hi > lo)
    vpgatherqq 0(%r13,%ymm4,8), %ymm3, %ymm5  # YMM5 = sorted[mid], YMM3 updated

    # cmp = (keys > sorted[mid])
    vpcmpgtq %ymm5, %ymm0, %ymm6     # YMM6 = (keys > sorted[mid]) ? -1 : 0

    # lo = blend(lo, mid+1, cmp)  ==  (lo & ~cmp) | (mid+1 & cmp)
    vpaddq %ymm14, %ymm4, %ymm7      # YMM7 = mid + 1
    vpxor %ymm15, %ymm6, %ymm3       # YMM3 = ~cmp
    vpand %ymm3, %ymm1, %ymm1        # YMM1 = lo & ~cmp
    vpand %ymm6, %ymm7, %ymm7        # YMM7 = (mid+1) & cmp
    vpor %ymm7, %ymm1, %ymm1         # YMM1 = lo_new

    # hi = blend(hi, mid, ~cmp)  ==  (hi & cmp) | (mid & ~cmp)
    vpand %ymm6, %ymm2, %ymm2        # YMM2 = hi & cmp
    vpand %ymm3, %ymm4, %ymm4        # YMM4 = mid & ~cmp
    vpor %ymm4, %ymm2, %ymm2         # YMM2 = hi_new

    jmp .Linner_loop

.Linner_done:
    # Store 4 indices (lo)
    vmovdqu %ymm1, (%r15,%rbx,8)     # idx[RBX*4 .. RBX*4+3] = lo
    addq $4, %rbx
    cmpq %rbp, %rbx
    jne .Lvector_loop

# Scalar remainder loop for q_rem keys (0..3)
.Lscalar_loop:
    testq %r11, %r11
    jz .Ldone

    movq %r11, %rcx                  # Counter = q_rem
    leaq (%r14,%rbp,8), %rsi         # keys + q_vec*4
    leaq (%r15,%rbp,8), %rdi         # idx  + q_vec*4

.Lscalar_key_loop:
    movq (%rsi), %rax                # Load key
    addq $8, %rsi                    # Advance keys pointer

    xorq %rdx, %rdx                  # lo = 0
    movq %r12, %r8                   # hi = n

.Lscalar_binsearch:
    cmpq %rdx, %r8
    jle .Lscalar_store               # If lo >= hi, done

    leaq (%rdx,%r8), %r9
    shrq %r9                         # mid = (lo + hi) / 2
    movq (%r13,%r9,8), %r10          # sorted[mid]
    cmpq %r10, %rax                  # Compare key with sorted[mid]
    jg .Lscalar_lo_update            # If key > sorted[mid] (i.e., sorted[mid] < key)
    movq %r9, %r8                    # hi = mid
    jmp .Lscalar_binsearch

.Lscalar_lo_update:
    leaq 1(%r9), %rdx                # lo = mid + 1
    jmp .Lscalar_binsearch

.Lscalar_store:
    movq %rdx, (%rdi)                # Store lo
    addq $8, %rdi                    # Advance idx pointer
    decq %rcx
    jne .Lscalar_key_loop

.Ldone:
    # Epilogue: restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
