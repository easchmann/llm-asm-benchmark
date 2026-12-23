.text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    push %rbx
    mov %rdi, %rbx          # rbx = n

    # Constants setup
    vpcmpeqq %ymm7, %ymm7, %ymm7   # ymm7 = all ones
    mov $1, %rax
    vmovq %rax, %xmm8
    vpbroadcastq %xmm8, %ymm8      # ymm8 = 1
    lea -1(%rbx), %rax
    vmovq %rax, %xmm12
    vpbroadcastq %xmm12, %ymm12    # ymm12 = n-1

    # Compute vector loop count (q/4) and remainder (q%4)
    mov %rdx, %r10
    and $3, %r10                # r10 = q % 4
    mov %rdx, %r9
    shr $2, %r9                 # r9 = q / 4
    test %r9, %r9
    jz .Lscalar_remainder

.Lvec_loop:
    vmovdqu (%rcx), %ymm4       # load 4 keys

    # Initialize lo = 0, hi = n
    vpxor %ymm0, %ymm0, %ymm0   # ymm0 = 0
    vmovq %rbx, %xmm1
    vpbroadcastq %xmm1, %ymm1   # ymm1 = n

    mov $64, %r11               # 64 iterations
.Lbs_loop:
    vpaddq %ymm0, %ymm1, %ymm2       # mid = lo + hi
    vpsrlq $1, %ymm2, %ymm2          # mid >>= 1
    vpminuq %ymm12, %ymm2, %ymm2     # mid = min(mid, n-1)

    vpcmpeqq %ymm3, %ymm3, %ymm3     # set mask to all ones
    vpgatherdq (%rsi,%ymm2,8), %ymm3, %ymm3  # gather sorted[mid] -> ymm3

    vpcmpgtq %ymm3, %ymm4, %ymm5     # ymm5 = (keys > pivot)
    vpandn %ymm5, %ymm7, %ymm6       # ymm6 = ~ymm5
    vpaddq %ymm8, %ymm2, %ymm9       # ymm9 = mid + 1

    # hi = blend(hi, mid, ~mask) = (hi & mask) | (mid & ~mask)
    vpand %ymm5, %ymm1, %ymm10       # hi & mask
    vpand %ymm6, %ymm2, %ymm11       # mid & ~mask
    vpor %ymm11, %ymm10, %ymm1       # hi = new hi

    # lo = blend(lo, mid+1, mask) = (lo & ~mask) | ((mid+1) & mask)
    vpand %ymm6, %ymm0, %ymm10       # lo & ~mask
    vpand %ymm5, %ymm9, %ymm11       # (mid+1) & mask
    vpor %ymm11, %ymm10, %ymm0       # lo = new lo

    dec %r11
    jnz .Lbs_loop

    vmovdqu %ymm0, (%r8)       # store 4 results

    add $32, %rcx              # advance keys by 4*8
    add $32, %r8               # advance idx by 4*8
    dec %r9
    jnz .Lvec_loop

.Lscalar_remainder:
    test %r10, %r10
    jz .Ldone

.Lscalar_loop:
    mov (%rcx), %rax           # key
    xor %rdx, %rdx             # lo = 0
    mov %rbx, %r9              # hi = n
.Lscalar_bs:
    cmp %rdx, %r9
    jge .Lscalar_done          # while (lo < hi)
    mov %rdx, %r11
    add %r9, %r11
    shr %r11                   # mid = (lo + hi) >> 1
    mov (%rsi,%r11,8), %rdi    # pivot = sorted[mid]
    cmp %rdi, %rax
    jg .Lkey_gt                # if (key > pivot)
    mov %r11, %r9              # hi = mid
    jmp .Lscalar_bs
.Lkey_gt:
    lea 1(%r11), %rdx          # lo = mid + 1
    jmp .Lscalar_bs
.Lscalar_done:
    mov %rdx, (%r8)            # store lo
    add $8, %rcx
    add $8, %r8
    dec %r10
    jnz .Lscalar_loop

.Ldone:
    pop %rbx
    ret
.size lower_bound, .-lower_bound
