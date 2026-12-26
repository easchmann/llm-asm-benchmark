    .text
    .globl lower_bound

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

lower_bound:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved registers for preservation
    movq %rdi, %rbx          # n
    movq %rsi, %r12          # sorted
    movq %rdx, %r13          # q
    movq %rcx, %r14          # keys
    movq %r8,  %r15          # idx

    # Prepare vector constants
    vpxor %ymm0, %ymm0, %ymm0       # zero vector (for lo initialization)
    vpcmpeqd %ymm8, %ymm8, %ymm8    # all ones (to build constant 1)
    vpsrlq $63, %ymm8, %ymm8        # now ymm8 = 1 in each 64-bit lane

    # Broadcast n into ymm2 for hi initialization
    vmovq %rbx, %xmm2
    vpbroadcastq %xmm2, %ymm2       # ymm2 = {n, n, n, n}

    xorq %r9, %r9                   # loop counter for keys, step 4

    # Check if we have at least 4 keys
    movq %r13, %rax
    subq $4, %rax
    jl .Lscalar_start               # if q < 4, skip vector loop

.Lvector_loop:
    # Load 4 keys from keys[r9]
    vmovdqu (%r14,%r9,8), %ymm0     # ymm0 = keys[0..3]

    # Initialize lo = 0, hi = n for all lanes
    vpxor %ymm1, %ymm1, %ymm1       # lo = 0
    vmovdqa %ymm2, %ymm3            # hi = n (copy of broadcasted n)

    # Inner binary search: fixed 64 iterations (since 64-bit indices)
    mov $64, %eax
.Lbinary_loop:
    # mid = (lo + hi) >> 1
    vpaddq %ymm1, %ymm3, %ymm4      # temp = lo + hi
    vpsrlq $1, %ymm4, %ymm4         # mid = temp >> 1

    # Gather sorted[mid] for each lane - use scalar loads instead to avoid gather issues
    # Extract each lane and load separately
    vpextrq $0, %xmm4, %r10
    movq (%r12,%r10,8), %r11
    vpinsrq $0, %r11, %xmm7, %xmm7
    vpextrq $1, %xmm4, %r10
    movq (%r12,%r10,8), %r11
    vpinsrq $1, %r11, %xmm7, %xmm7
    vpextrq $2, %xmm4, %r10
    movq (%r12,%r10,8), %r11
    vpinsrq $2, %r11, %xmm7, %xmm7
    vpextrq $3, %xmm4, %r10
    movq (%r12,%r10,8), %r11
    vpinsrq $3, %r11, %xmm7, %xmm7

    # Compare sorted[mid] >= key
    vpcmpgtq %ymm0, %ymm7, %ymm6    # ymm6 = (sorted[mid] > key) ? -1 : 0
    vpcmpeqq %ymm0, %ymm7, %ymm9    # ymm9 = (sorted[mid] == key) ? -1 : 0
    vpor %ymm6, %ymm9, %ymm6        # ymm6 = (>=) mask

    # For lanes where condition true: hi = mid; otherwise lo = mid+1
    vpblendvb %ymm6, %ymm4, %ymm3, %ymm3  # hi = mask ? mid : hi
    vpaddq %ymm4, %ymm8, %ymm9            # mid+1
    vpxor %ymm6, %ymm8, %ymm6             # invert mask for lo update (keep lo where >=, use mid+1 elsewhere)
    vpblendvb %ymm6, %ymm9, %ymm1, %ymm1  # lo = mask_inv ? mid+1 : lo

    decq %rax
    jnz .Lbinary_loop

    # Store result indices (lo) to idx[r9]
    vmovdqu %ymm1, (%r15,%r9,8)

    addq $4, %r9
    movq %r13, %rax
    subq $4, %rax
    cmpq %r9, %rax
    jge .Lvector_loop

.Lscalar_start:
    # Scalar remainder processing (r9 = current index)
    cmpq %r13, %r9
    jge .Ldone

.Lscalar_loop:
    movq (%r14,%r9,8), %rcx        # load key
    xorl %edi, %edi               # lo = 0
    movq %rbx, %rsi               # hi = n

.Lscalar_binary:
    cmpq %rsi, %rdi
    jge .Lscalar_store

    movq %rdi, %rax
    addq %rsi, %rax
    shrq $1, %rax                 # mid = (lo + hi) >> 1

    movq (%r12,%rax,8), %rdx      # load sorted[mid]
    cmpq %rcx, %rdx
    jl .Lscalar_less
    movq %rax, %rsi               # hi = mid
    jmp .Lscalar_binary
.Lscalar_less:
    leaq 1(%rax), %rdi            # lo = mid + 1
    jmp .Lscalar_binary

.Lscalar_store:
    movq %rdi, (%r15,%r9,8)       # store result
    incq %r9
    cmpq %r13, %r9
    jl .Lscalar_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
