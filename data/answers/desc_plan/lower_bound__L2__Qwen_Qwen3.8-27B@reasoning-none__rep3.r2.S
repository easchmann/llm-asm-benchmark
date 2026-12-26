/* lower_bound: x86-64, AT&T syntax, System V ABI
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 * 
 * Uses AVX2 for vectorized operations.
 * 
 * System V AMD64 ABI:
 *   %rdi = n
 *   %rsi = sorted
 *   %rdx = q
 *   %rcx = keys
 *   %r8  = idx
 *
 * Callee-saved registers used: %rbx, %r12, %r13, %r14, %r15
 * Caller-saved registers used: %rax, %rcx, %rdx, %r8, %r9, %r10, %r11
 * YMM registers: caller-saved (volatile), can be clobbered freely.
 */

    .text
    .globl lower_bound
    .p2align 4

lower_bound:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments to callee-saved registers
    movq    %rdi, %r11        # r11 = n
    movq    %rsi, %r12        # r12 = sorted pointer
    movq    %rdx, %rbx        # rbx = q (remaining count)
    movq    %rcx, %r14        # r14 = keys pointer
    movq    %r8,  %r15        # r15 = idx pointer

    testq   %rbx, %rbx
    je      .Ldone

    # Broadcast n into a stack location for vector loading
    movq    %r11, -8(%rsp)

.Lvec_loop:
    cmpq    $4, %rbx
    jl      .Lscalar_start

    # Load 4 keys
    vmovdqu %ymm3, (%r14)
    addq    $32, %r14

    # Initialize low = 0, high = n
    vxorps  %ymm0, %ymm0, %ymm0          # low = 0
    vpmovzxdq %xmm1, %xmm1, -8(%rsp)     # load n into xmm1 (zero-extended)
    vpbroadcastq %ymm1, %xmm1            # broadcast n to all 4 lanes

.Lvec_inner:
    # Check termination: low == high for all lanes
    vpsubq  %ymm5, %ymm1, %ymm0          # diff = high - low
    vxorps  %ymm6, %ymm6, %ymm6          # zero vector
    vpcmpeqq %ymm6, %ymm6, %ymm5         # mask where diff == 0
    vptest  %ymm5, %ymm5
    jz      .Lvec_done

    # mid = (low + high) >> 1
    vpaddq  %ymm2, %ymm0, %ymm1          # sum = low + high
    vpsrlq  %ymm2, %ymm2, $1             # mid = sum >> 1

    # Gather sorted[mid]
    vgatherdq ymm4, (%r12), %ymm2, 8

    # Compare: sorted[mid] < key ?
    vpcmpltdq %ymm5, %ymm4, %ymm3        # mask: 1 where sorted[mid] < key

    # mid + 1
    vpaddd  %ymm7, %ymm2, $1

    # Update low: if sorted[mid] < key, low = mid + 1; else low unchanged
    vpblendmdq %ymm0, %ymm0, %ymm7, %ymm5

    # Update high: if sorted[mid] >= key, high = mid; else high unchanged
    # Need inverse mask: ~mask
    vpcmpeqq %ymm6, %ymm1, %ymm1           # ymm6 = all 1s
    vpxorq   %ymm6, %ymm6, %ymm5            # ymm6 = ~ymm5 = mask for "not less than"
    vpblendmdq %ymm1, %ymm1, %ymm2, %ymm6  # high update: if sorted[mid] >= key, high = mid

    jmp     .Lvec_inner

.Lvec_done:
    # Store results
    vmovdqu (%r15), %ymm0
    addq    $32, %r15
    subq    $4, %rbx
    jmp     .Lvec_loop

.Lscalar_start:
    testq   %rbx, %rbx
    je      .Ldone

.Lscalar_loop:
    movq    (%r14), %rax        # key
    addq    $8, %r14

    xorq    %r10, %r10          # low = 0
    movq    %r11, %r13          # high = n

.Lscalar_bs:
    cmpq    %r10, %r13
    jge     .Lscalar_store
    addq    %r10, %r13
    sarq    $1, %r13            # mid = (low + high) >> 1
    movq    (%r12, %r13, 8), %rsi  # val = sorted[mid]
    cmpq    %rax, %rsi
    jge     .Lscalar_left
    addq    $1, %r13
    movq    %r13, %r10          # low = mid + 1
    jmp     .Lscalar_bs
.Lscalar_left:
    # high = mid; r13 already holds mid
    jmp     .Lscalar_bs

.Lscalar_store:
    movq    %r10, (%r15)        # store low (which equals high)
    addq    $8, %r15
    subq    $1, %rbx
    testq   %rbx, %rbx
    jne     .Lscalar_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
