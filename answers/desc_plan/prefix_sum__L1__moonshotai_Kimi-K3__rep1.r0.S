# prefix_sum.S -- x86-64 (System V AMD64), GNU as, AT&T syntax
#
# void prefix_sum(long n, const long *a, long *out)
#
#   s = 0
#   for i in [0, n): s += a[i]; out[i] = s
#
# Arguments:
#   rdi = n  (>= 1)
#   rsi = a
#   rdx = out
#
# Register use (all caller-saved; no stack frame, no calls):
#   rcx  = element index i (scaled by 8 in SIB addressing)
#   r8   = n4 = n & -4 (vector-loop bound); scalar temp in tail
#   rax  = scalar running sum in tail
#   ymm0 = chunk -> in-register prefix -> outputs
#   ymm1 = shuffle/blend temp
#   ymm2 = all-zeros constant
#   ymm3 = running total broadcast to all 4 lanes

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function

prefix_sum:
        xorl    %ecx, %ecx              # i = 0
        movq    %rdi, %r8
        andq    $-4, %r8                # n4 = n & -4
        vpxor   %ymm2, %ymm2, %ymm2     # zero constant
        vpxor   %ymm3, %ymm3, %ymm3     # running total = 0 (broadcast)
        testq   %r8, %r8
        jz      .Ltail                  # n < 4: straight to scalar tail

        .p2align 4
.Lvec:                                  # 4 elements (32 bytes) per iteration
        vmovdqu (%rsi,%rcx,8), %ymm0    # ymm0 = [a0, a1, a2, a3]
        vpslldq $8, %ymm0, %ymm1        #       [0,  a0, 0,  a2] (per 128-bit lane)
        vpaddq  %ymm1, %ymm0, %ymm0     #       [a0, a0+a1, a2, a2+a3]
        vpermq  $0x50, %ymm0, %ymm1     #       [a0, a0, a0+a1, a0+a1]
        vpblendd $0xF0, %ymm1, %ymm2, %ymm1   # [0, 0, a0+a1, a0+a1]
        vpaddq  %ymm1, %ymm0, %ymm0     # full 4-wide prefix
        vpaddq  %ymm3, %ymm0, %ymm0     # add broadcast running total
        vmovdqu %ymm0, (%rdx,%rcx,8)    # out[i..i+3] = results
        vpermq  $0xFF, %ymm0, %ymm3     # broadcast lane 3 = new running total
        addq    $4, %rcx
        cmpq    %r8, %rcx
        jb      .Lvec

.Ltail:
        vmovq   %xmm3, %rax             # s = running total (0 if n < 4)
        cmpq    %rdi, %rcx
        jae     .Ldone                  # n multiple of 4: no remainder
.Lscalar:                               # remaining 1-3 elements
        movq    (%rsi,%rcx,8), %r8
        addq    %r8, %rax               # s += a[i]
        movq    %rax, (%rdx,%rcx,8)     # out[i] = s
        incq    %rcx
        cmpq    %rdi, %rcx
        jb      .Lscalar

.Ldone:
        vzeroupper
        ret

        .size   prefix_sum, .-prefix_sum
        .section .note.GNU-stack,"",@progbits
