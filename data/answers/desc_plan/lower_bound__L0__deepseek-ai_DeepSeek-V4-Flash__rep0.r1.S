    .text
    .globl lower_bound

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx

lower_bound:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save parameters in callee-saved registers
    movq %rdi, %r12          # n
    movq %rdx, %r13          # q
    movq %rcx, %r14          # keys base
    movq %r8,  %r15          # idx base

    xorl %r9d, %r9d          # t = 0

    # Main loop: process 4 keys at a time with AVX2
    movq %r13, %rax
    subq $4, %rax
    jl  .Lremainder_entry    # if q < 4, go to scalar loop

.Lvector_loop:
    # Check if at least 4 keys remain
    leaq 4(%r9), %r10
    cmpq %r13, %r10
    jg  .Lremainder_entry

    # Load 4 keys into ymm0
    movq %r9, %r10
    shlq $3, %r10            # t * 8
    vmovdqu (%r14,%r10), %ymm0   # [k3, k2, k1, k0] (low to high)

    # Initialize lo = [0,0,0,0], hi = [n,n,n,n]
    vpxor %ymm1, %ymm1, %ymm1    # lo = 0
    vpbroadcastq %r12, %ymm2     # hi = n

    # Binary search loop for 4 lanes
    xorl %r11d, %r11d
    .Lbs_loop4:
    # Check if any lane has lo < hi
    vpxor %ymm3, %ymm3, %ymm3
    vpcmpgtq %ymm2, %ymm1, %ymm3   # lo > hi (inverted check)
    vpcmpgtq %ymm1, %ymm2, %ymm4   # hi > lo
    vpor %ymm3, %ymm4, %ymm3       # lo != hi, but we need lo < hi
    # Actually just check lo < hi correctly:
    vpxor %ymm3, %ymm3, %ymm3
    vpcmpgtq %ymm1, %ymm2, %ymm3   # hi > lo → lo < hi
    vptest %ymm3, %ymm3
    jz  .Lbs_done4                  # if no lane has lo < hi, done

    # mid = lo + (hi - lo) / 2
    vpsubq %ymm1, %ymm2, %ymm4      # hi - lo
    vpsrlq $1, %ymm4, %ymm4         # (hi - lo) / 2
    vpaddq %ymm1, %ymm4, %ymm5      # mid = lo + ...

    # Load sorted[mid] for each lane using scalar loads
    vmovq %xmm5, %rax               # mid[0]
    movq (%rsi,%rax,8), %rbx
    vmovq %rbx, %xmm6

    vpextrq $1, %xmm5, %rax
    movq (%rsi,%rax,8), %rbx
    vpinsrq $1, %rbx, %xmm6, %xmm6

    vpextrq $2, %xmm5, %rax
    movq (%rsi,%rax,8), %rbx
    vpinsrq $2, %rbx, %xmm6, %xmm6

    vpextrq $3, %xmm5, %rax
    movq (%rsi,%rax,8), %rbx
    vpinsrq $3, %rbx, %xmm6, %xmm6

    # Handle upper 128-bit lane
    vextracti128 $1, %ymm5, %xmm7
    vmovq %xmm7, %rax
    movq (%rsi,%rax,8), %rbx
    vmovq %rbx, %xmm8
    vpextrq $1, %xmm7, %rax
    movq (%rsi,%rax,8), %rbx
    vpinsrq $1, %rbx, %xmm8, %xmm8
    vpextrq $2, %xmm7, %rax
    movq (%rsi,%rax,8), %rbx
    vpinsrq $2, %rbx, %xmm8, %xmm8
    vpextrq $3, %xmm7, %rax
    movq (%rsi,%rax,8), %rbx
    vpinsrq $3, %rbx, %xmm8, %xmm8

    # Combine upper and lower lanes
    vinserti128 $1, %xmm8, %ymm6, %ymm6
    # Now ymm6 = [sorted[mid3], sorted[mid2], sorted[mid1], sorted[mid0]]

    # Compare sorted[mid] < key → update lo, else hi
    # mask = (sorted[mid] < key) ? 1 : 0 for each lane
    vpcmpgtq %ymm0, %ymm6, %ymm7    # key > sorted[mid] → sorted[mid] < key
    vpand %ymm7, %ymm7, %ymm7       # keep mask (all ones where true)

    # For lanes where true: lo = mid + 1, else hi = mid
    # Since mask is all-ones for true, we can use it directly
    # new_lo = (mask & (mid + 1)) | (~mask & lo)
    # new_hi = (mask & hi) | (~mask & mid)

    vpaddq %ymm7, %ymm5, %ymm8      # mid + mask*1 (works since mask = 1 or 0)
    # But mask is all-ones, so mid + all-ones = mid - 1, not mid + 1
    # Need correct approach
    vpcmpeqd %ymm9, %ymm9, %ymm9    # all ones
    vpxor %ymm9, %ymm7, %ymm10      # ~mask
    vpand %ymm7, %ymm5, %ymm8       # mid where true
    vpaddq %ymm8, %ymm7, %ymm8      # mid + 1 where true (since mask=1 in low bit)
    vpand %ymm10, %ymm1, %ymm11     # lo where false
    vpor %ymm8, %ymm11, %ymm1       # new lo

    # new hi: where true → keep old hi, where false → mid
    vpand %ymm7, %ymm2, %ymm8       # hi where true
    vpand %ymm10, %ymm5, %ymm9      # mid where false
    vpor %ymm9, %ymm8, %ymm2        # new hi

    jmp .Lbs_loop4

.Lbs_done4:
    # Store results for 4 lanes
    movq %r9, %r10
    shlq $3, %r10
    vmovq %xmm1, %rax
    movq %rax, (%r15,%r10)
    vpextrq $1, %xmm1, %rax
    movq %rax, 8(%r15,%r10)
    vpextrq $2, %xmm1, %rax
    movq %rax, 16(%r15,%r10)
    vpextrq $3, %xmm1, %rax
    movq %rax, 24(%r15,%r10)

    addq $4, %r9
    jmp .Lvector_loop

.Lremainder_entry:
    # Scalar loop for remaining keys
    cmpq %r13, %r9
    jge .Ldone

.Lscalar_loop:
    movq %r9, %r10
    shlq $3, %r10
    movq (%r14,%r10), %r10        # key = keys[t]

    # Binary search scalar
    xorl %eax, %eax               # lo = 0
    movq %r12, %rdx               # hi = n
.Lbs_loop:
    cmpq %rdx, %rax
    jge .Lbs_done

    # mid = lo + (hi - lo) / 2
    movq %rdx, %rcx
    subq %rax, %rcx               # hi - lo
    shrq $1, %rcx                 # >> 1 (logical, value non-negative)
    addq %rax, %rcx               # lo + ...

    # load sorted[mid]
    movq (%rsi,%rcx,8), %rbx
    cmpq %r10, %rbx
    jge .Lelse
    # sorted[mid] < key
    leaq 1(%rcx), %rax            # lo = mid + 1
    jmp .Lbs_loop
.Lelse:
    movq %rcx, %rdx               # hi = mid
    jmp .Lbs_loop

.Lbs_done:
    # store result
    movq %r9, %rcx
    shlq $3, %rcx
    movq %rax, (%r15,%rcx)

    incq %r9
    cmpq %r13, %r9
    jl  .Lscalar_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
