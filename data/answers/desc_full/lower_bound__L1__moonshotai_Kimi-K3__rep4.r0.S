/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *
 *   rdi = n        rsi = sorted    rdx = q
 *   rcx = keys     r8  = idx
 *
 * For each t: idx[t] = smallest i in [0,n] with i==n or sorted[i] >= keys[t]
 * (classic lower_bound binary search).  Four queries are processed per
 * iteration with AVX2 (vpgatherqq); the 0..3 leftover queries use a
 * branch-free scalar binary search.
 */
    .text
    .globl  lower_bound
    .type   lower_bound, @function
    .p2align 4
lower_bound:
    pushq   %rbx
    pushq   %r12
    xorl    %r9d, %r9d               # t = 0

    # vector constants
    movl    $1, %eax
    vmovq   %rax, %xmm7
    vpbroadcastq %xmm7, %ymm7        # 1 in every lane
    vmovq   %rdi, %xmm6
    vpbroadcastq %xmm6, %ymm6        # n in every lane

# ---------------- four queries per iteration ----------------
.Lnext4:
    leaq    4(%r9), %rax
    cmpq    %rax, %rdx               # q < t+4 -> scalar tail
    jb      .Ltail

    vmovdqu (%rcx,%r9,8), %ymm0      # keys[t..t+3]
    vpxor   %ymm1, %ymm1, %ymm1      # lo = 0
    vmovdqa %ymm6, %ymm2             # hi = n

.Lsearch4:
    vpcmpgtq %ymm1, %ymm2, %ymm3     # active = (hi > lo)
    vptest   %ymm3, %ymm3
    jz       .Lstore4                # every lane finished
    vpsubq   %ymm1, %ymm2, %ymm5     # hi - lo
    vpsrlq   $1, %ymm5, %ymm5
    vpaddq   %ymm1, %ymm5, %ymm5     # mid = lo + (hi-lo)/2
    vmovdqa  %ymm0, %ymm4            # val: default = key for idle lanes
    vpgatherqq %ymm3, (%rsi,%ymm5,8), %ymm4  # val[active] = sorted[mid]
    vpcmpgtq %ymm4, %ymm0, %ymm3     # cond = (key > val) == (sorted[mid] < key)
    vpaddq   %ymm7, %ymm5, %ymm4     # mid + 1
    vpblendvb %ymm3, %ymm4, %ymm1, %ymm1   # lo = cond ? mid+1 : lo
    vpblendvb %ymm3, %ymm2, %ymm5, %ymm2   # hi = cond ? hi   : mid
    jmp      .Lsearch4

.Lstore4:
    vmovdqu %ymm1, (%r8,%r9,8)       # lo == answer for each lane
    addq    $4, %r9
    jmp     .Lnext4

# ---------------- scalar tail (0..3 queries) ----------------
    .p2align 4
.Ltail:
    cmpq    %r9, %rdx
    jbe     .Ldone
    movq    (%rcx,%r9,8), %rax       # key
    xorl    %r10d, %r10d             # lo = 0
    movq    %rdi, %r11               # hi = n
.Lsearch1:
    cmpq    %r10, %r11
    jbe     .Lstore1
    movq    %r11, %rbx
    subq    %r10, %rbx
    shrq    %rbx
    addq    %r10, %rbx               # mid = lo + (hi-lo)/2
    movq    (%rsi,%rbx,8), %r12      # sorted[mid]
    cmpq    %rax, %r12               # flags from sorted[mid] - key
    leaq    1(%rbx), %r12            # mid+1 (LEA preserves flags)
    cmovl   %r12, %r10               # sorted[mid] <  key -> lo = mid+1
    cmovge  %rbx, %r11               # sorted[mid] >= key -> hi = mid
    jmp     .Lsearch1
.Lstore1:
    movq    %r10, (%r8,%r9,8)
    incq    %r9
    jmp     .Ltail

.Ldone:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
