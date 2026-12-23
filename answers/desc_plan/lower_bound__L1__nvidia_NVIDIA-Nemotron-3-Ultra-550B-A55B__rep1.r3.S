.text
.globl lower_bound
.type lower_bound, @function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# RDI = n, RSI = sorted, RDX = q, RCX = keys, R8 = idx

# Callee-saved registers: RBX, RBP, R12, R13, R14, R15
# RBX  = n
# R12  = q
# R13  = sorted
# R14  = keys
# R15  = idx
# RBP  = q4 (q rounded down to multiple of 4)
# R9   = loop index (element index, 0, 4, 8, ...)
# R10  = current key (scalar)
# R11  = binary search low / result
# RAX  = binary search high
# RCX  = binary search mid
# RDX  = binary search val (sorted[mid])
# YMM0 = 4 keys loaded from keys
# XMM2 = results for lanes 0,1
# XMM3 = results for lanes 2,3

.macro BINARY_SEARCH
    xorq    %r11, %r11          # low = 0
    movq    %rbx, %rax          # high = n
    .Lbs_loop_\@:
    cmpq    %r11, %rax
    jge     .Lbs_done_\@        # if (low >= high) break
    leaq    (%r11,%rax), %rcx   # mid = low + high
    shrq    $1, %rcx            # mid >>= 1
    movq    (%r13,%rcx,8), %rdx # val = sorted[mid]
    cmpq    %rdx, %r10          # compare key (r10) with val
    jg      .Lbs_gt_\@          # if (key > val)
    # key <= val
    movq    %rcx, %rax          # high = mid
    jmp     .Lbs_loop_\@
    .Lbs_gt_\@:
    leaq    1(%rcx), %r11       # low = mid + 1
    jmp     .Lbs_loop_\@
    .Lbs_done_\@:
.endm

lower_bound:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers
    movq    %rdi, %rbx      # n
    movq    %rsi, %r13      # sorted
    movq    %rdx, %r12      # q
    movq    %rcx, %r14      # keys
    movq    %r8,  %r15      # idx

    # Compute q4 = q & ~3 (largest multiple of 4 <= q)
    movq    %r12, %rbp
    andq    $-4, %rbp

    # Initialize batch index
    xorq    %r9, %r9

.Lvector_loop:
    cmpq    %r9, %rbp
    jae     .Lremainder_loop

    # Load 4 keys from keys[r9] into YMM0
    vmovupd (%r14,%r9,8), %ymm0

    # Process lane 0 (low 64 bits of low 128)
    vmovq   %xmm0, %r10
    BINARY_SEARCH
    vpinsrq $0, %r11, %xmm2, %xmm2

    # Process lane 1 (high 64 bits of low 128)
    vpextrq $1, %xmm0, %r10
    BINARY_SEARCH
    vpinsrq $1, %r11, %xmm2, %xmm2

    # Extract high 128 bits (lanes 2 and 3) into XMM1
    vextracti128 $1, %ymm0, %xmm1

    # Process lane 2 (low 64 bits of high 128)
    vmovq   %xmm1, %r10
    BINARY_SEARCH
    vpinsrq $0, %r11, %xmm3, %xmm3

    # Process lane 3 (high 64 bits of high 128)
    vpextrq $1, %xmm1, %r10
    BINARY_SEARCH
    vpinsrq $1, %r11, %xmm3, %xmm3

    # Store 4 results to idx[r9] as two 128-bit stores
    vmovupd %xmm2, (%r15,%r9,8)
    vmovupd %xmm3, 16(%r15,%r9,8)

    addq    $4, %r9
    jmp     .Lvector_loop

.Lremainder_loop:
    cmpq    %r9, %r12
    jae     .Ldone

    # Scalar load key
    movq    (%r14,%r9,8), %r10
    BINARY_SEARCH
    # Scalar store result
    movq    %r11, (%r15,%r9,8)

    incq    %r9
    jmp     .Lremainder_loop

.Ldone:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size lower_bound, .-lower_bound
