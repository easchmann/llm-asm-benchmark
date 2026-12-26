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
# R8   = binary search mid+1
# RDX  = binary search val (sorted[mid])
# YMM0 = 4 keys loaded from keys
# YMM1 = 4 results to store to idx

.macro BINARY_SEARCH
    xorq    %r11, %r11          # low = 0
    movq    %rbx, %rax          # high = n
1:  cmpq    %r11, %rax
    jae     2f                  # if (low >= high) break
    leaq    (%r11,%rax), %rcx   # mid = low + high
    shrq    $1, %rcx            # mid >>= 1
    leaq    1(%rcx), %r8        # mid1 = mid + 1
    movq    (%r13,%rcx,8), %rdx # val = sorted[mid]
    cmpq    %rdx, %r10          # compare key (r10) with val
    cmovg   %r8, %r11           # if (key > val) low = mid1
    cmovle  %rcx, %rax          # if (key <= val) high = mid
    jmp     1b
2:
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

    # Lane 0
    vmovq   %xmm0, %r10
    BINARY_SEARCH
    vpinsrq $0, %r11, %ymm1, %ymm1

    # Lane 1
    vpextrq $1, %ymm0, %r10
    BINARY_SEARCH
    vpinsrq $1, %r11, %ymm1, %ymm1

    # Lane 2
    vpextrq $2, %ymm0, %r10
    BINARY_SEARCH
    vpinsrq $2, %r11, %ymm1, %ymm1

    # Lane 3
    vpextrq $3, %ymm0, %r10
    BINARY_SEARCH
    vpinsrq $3, %r11, %ymm1, %ymm1

    # Store 4 results to idx[r9]
    vmovupd %ymm1, (%r15,%r9,8)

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
