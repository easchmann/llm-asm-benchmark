# lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# GNU as, AT&T syntax, x86-64 SysV, AVX2 (no AVX-512), no external calls.
#
# Vector path: batches of 4 queries, simultaneous branchless binary search.
# Scalar tail: last q & 3 queries.

        .text
        .globl  lower_bound
        .type   lower_bound, @function
        .p2align 4
lower_bound:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
                                # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
        movq    %rdi, %rbp              # rbp = n
        movq    %rcx, %r13              # r13 = keys base
        movq    %r8,  %r14              # r14 = idx base
        movq    %rdx, %r12              # r12 = q
        movq    %rdx, %r10
        andq    $-4, %r10               # r10 = q_full = q & ~3 (vector part count)

        vpcmpeqq %ymm9, %ymm9, %ymm9    # ymm9 = all ones
        vpxor    %ymm10, %ymm10, %ymm10 # ymm10 = zero

        xorl    %ebx, %ebx              # rbx = group element index (0,4,8,...)

.Lgroup_loop:
        cmpq    %r10, %rbx
        jae     .Ltail

        # --- group init: keys, lo = 0, hi = n ---
        vmovdqu (%r13,%rbx,8), %ymm0    # ymm0 = keys[rbx..rbx+3]
        vpxor   %ymm1, %ymm1, %ymm1     # ymm1 = lo = 0
        movq    %rbp, %rdi
        vmovq   %rdi, %xmm2
        vpbroadcastq %xmm2, %ymm2       # ymm2 = hi = n

.Lsearch:
        vpsubq   %ymm1, %ymm2, %ymm5    # ymm5 = diff = hi - lo
        vpcmpgtq %ymm10, %ymm5, %ymm6   # ymm6 = A = (diff > 0) per qword lane
        vmovdqa  %ymm6, %ymm13          # save A (the gather will destroy the mask reg)
        vpmovmskb %ymm6, %eax
        testl    %eax, %eax
        je       .Lstore                # no lane still searching

        vpsrlq   $1, %ymm5, %ymm3
        vpaddq   %ymm1, %ymm3, %ymm3    # ymm3 = mid = lo + (diff >> 1)  (mid <= n-1 when active)
        vpgatherqq %ymm6, (%rsi,%ymm3,8), %ymm4   # ymm4 = sorted[mid]; inactive lanes not read
        vpcmpgtq %ymm4, %ymm0, %ymm7    # ymm7 = cond = (key > sorted[mid])  -> probe too small
        vpaddq   %ymm3, %ymm9, %ymm8    # ymm8 = mid + 1

        # lo = (A & cond) ? mid+1 : lo   -- done with and/or/xor only (no vpblendvb)
        vpand    %ymm7, %ymm13, %ymm11  # M1 = A & cond
        vpand    %ymm8, %ymm11, %ymm12  # M1 & (mid+1)
        vpxor    %ymm11, %ymm9, %ymm11  # ~M1
        vpand    %ymm1, %ymm11, %ymm14  # ~M1 & lo
        vpor     %ymm12, %ymm14, %ymm1  # new lo

        # hi = (A & ~cond) ? mid : hi
        vpxor    %ymm7, %ymm9, %ymm11   # ~cond
        vpand    %ymm11, %ymm13, %ymm11 # M2 = A & ~cond
        vpand    %ymm3, %ymm11, %ymm12  # M2 & mid
        vpxor    %ymm11, %ymm9, %ymm11  # ~M2
        vpand    %ymm2, %ymm11, %ymm14  # ~M2 & hi
        vpor     %ymm12, %ymm14, %ymm2  # new hi

        jmp     .Lsearch

.Lstore:
        vmovdqu %ymm1, (%r14,%rbx,8)    # idx[rbx..rbx+3] = converged lo values
        addq    $4, %rbx
        jmp     .Lgroup_loop

# --- scalar tail for the remaining q & 3 queries ---
.Ltail:
        movq    %r12, %rdx
        andl    $3, %edx
        testl   %edx, %edx
        je      .Ldone
        leaq    (%r13,%rbx,8), %rcx     # keys tail pointer
        leaq    (%r14,%rbx,8), %r9      # idx tail pointer

.Ltail_loop:
        movq    (%rcx), %rdi            # key
        xorl    %eax, %eax              # lo = 0
        movq    %rbp, %r10              # hi = n

.Ls_loop:
        cmpq    %r10, %rax
        jae     .Ls_done
        movq    %r10, %r11
        subq    %rax, %r11
        shrq    $1, %r11
        addq    %rax, %r11              # mid = lo + ((hi - lo) >> 1)
        cmpq    %rdi, (%rsi,%r11,8)     # sorted[mid] vs key
        jge     .Ls_hi                  # sorted[mid] >= key -> hi = mid
        leaq    1(%r11), %rax           # sorted[mid] <  key -> lo = mid + 1
        jmp     .Ls_loop
.Ls_hi:
        movq    %r11, %r10
        jmp     .Ls_loop

.Ls_done:
        movq    %rax, (%r9)             # idx[i] = lo
        addq    $8, %rcx
        addq    $8, %r9
        decq    %rdx
        jne     .Ltail_loop

.Ldone:
        vzeroupper
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   lower_bound, . - lower_bound
