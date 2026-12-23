    .text
    .globl lower_bound
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx

lower_bound:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save args
    movq    %rdi, %r15          # r15 = n
    movq    %rsi, %r14          # r14 = sorted
    movq    %rcx, %rbx          # rbx = keys
    movq    %r8,  %r12          # r12 = idx
    movq    %rdx, %r13          # r13 = q (original)

    # rdx = q % 4, rcx = q / 4
    movq    %rdx, %rax
    shrq    $2, %rax
    movq    %rax, %rcx          # group count
    movq    %rdx, %rdx          # this is q still
    andq    $3, %rdx            # remainder

    testq   %rcx, %rcx
    jz      .Lprocess_remainder

.Lgroup_loop:
    # Load 4 keys
    vmovdqu (%rbx), %ymm0       # ymm0 = keys

    # lo = zeros, hi = n broadcast
    vpxor   %ymm1, %ymm1, %ymm1
    vpbroadcastq %r15, %ymm2

    # Fixed 64 iterations (enough for any 64-bit n)
    mov     $64, %r11d

.Lbinary_loop:
    # mid = (lo+hi)>>1
    vpaddq   %ymm1, %ymm2, %ymm4
    vpsrlq   $1, %ymm4, %ymm5   # ymm5 = mid per lane

    # Gather: set mask to all ones
    vpcmpeqd %ymm6, %ymm6, %ymm6   # ymm6 = 0xFF... (mask)
    vpgatherqq (%r14,%ymm5,8), %ymm6  # ymm6 = sorted[mid] per lane

    # Compare: key > sorted[mid] ? 
    vpcmpgtq %ymm6, %ymm0, %ymm7   # ymm7 = (key > sorted[mid]) ? -1 : 0

    # mid+1
    vpcmpeqd %ymm8, %ymm8, %ymm8
    vpsubq   %ymm8, %ymm5, %ymm8   # ymm8 = mid+1

    # For lo update: if mask true (key>sorted[mid]), set lo=mid+1 else keep lo
    vpblendvb %ymm7, %ymm8, %ymm1, %ymm1

    # For hi update: if mask false, set hi=mid else keep hi
    # Compute ~ymm7 (complement within each lane)
    vpxor    %ymm7, %ymm8, %ymm9   # wrong: this is not ~ymm7; we need all-ones xor
    # Actually use all-ones vector:
    vpcmpeqd %ymm10, %ymm10, %ymm10
    vpxor    %ymm7, %ymm10, %ymm9   # ymm9 = ~ymm7 (since all ones)

    vpblendvb %ymm9, %ymm5, %ymm2, %ymm2   # hi = (ymm9) ? mid : hi

    decl    %r11d
    jnz     .Lbinary_loop

    # Store result lo
    vmovdqu %ymm1, (%r12)

    addq    $32, %rbx
    addq    $32, %r12
    decq    %rcx
    jnz     .Lgroup_loop

.Lprocess_remainder:
    testq   %rdx, %rdx
    jz      .Ldone

.Lrem_loop:
    movq    (%rbx), %rax        # key
    xorl    %r9d, %r9d          # lo=0
    movq    %r15, %r10          # hi=n

.Lrem_bs:
    cmpq    %r9, %r10
    jle     .Lrem_done
    movq    %r10, %r11
    subq    %r9, %r11
    shrq    $1, %r11
    addq    %r9, %r11           # mid
    movq    (%r14,%r11,8), %rdi
    cmpq    %rax, %rdi
    jge     .Lrem_else
    leaq    1(%r11), %r9
    jmp     .Lrem_bs
.Lrem_else:
    movq    %r11, %r10
    jmp     .Lrem_bs

.Lrem_done:
    movq    %r9, (%r12)
    addq    $8, %rbx
    addq    $8, %r12
    decq    %rdx
    jnz     .Lrem_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
