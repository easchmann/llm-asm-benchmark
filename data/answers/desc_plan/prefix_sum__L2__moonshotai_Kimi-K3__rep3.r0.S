# prefix_sum: inclusive prefix sum over n int64 elements
#   void prefix_sum(long n, const long *a, long *out)
# System V AMD64: rdi = n, rsi = a, rdx = out
# AVX2 main loop (4 longs / 32 bytes per iteration) + scalar tail.
# No calls, no stack usage, no callee-saved registers touched.

    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    # r8 = n4 = n rounded down to a multiple of 4 (vector-loop bound)
    movq    %rdi, %r8
    andq    $-4, %r8

    xorl    %ecx, %ecx                  # rcx = i = 0
    vpxor   %ymm2, %ymm2, %ymm2         # ymm2 = carry: all lanes = running sum (0)
    vmovdqu .Lmask(%rip), %ymm3         # ymm3 = {0, 0, -1, -1} lane mask

# ---- main AVX2 loop: while (i < n4) process a[i..i+3] ----
.Lvec_loop:
    cmpq    %r8, %rcx
    jge     .Ltail_setup

    vmovdqu (%rsi,%rcx,8), %ymm0        # ymm0 = x = {x0,x1,x2,x3}

    # in-register 4-lane inclusive scan of x
    vpslldq $8, %ymm0, %ymm1            # {0,x0 | 0,x2}  (per-128-lane byte shift)
    vpaddq  %ymm1, %ymm0, %ymm0         # {x0, x0+x1, x2, x2+x3}
    vpermq  $0x55, %ymm0, %ymm1         # all lanes = lane1 = x0+x1
    vpand   %ymm3, %ymm1, %ymm1         # {0, 0, x0+x1, x0+x1}
    vpaddq  %ymm1, %ymm0, %ymm0         # {x0, x0+x1, x0+x1+x2, x0+x1+x2+x3}

    vpaddq  %ymm2, %ymm0, %ymm0         # add running sum (carry) to all lanes
    vmovdqu %ymm0, (%rdx,%rcx,8)        # store out[i..i+3]

    vpermq  $0xFF, %ymm0, %ymm2         # new carry = broadcast lane3

    addq    $4, %rcx
    jmp     .Lvec_loop

# ---- hand off to scalar tail ----
.Ltail_setup:
    vmovq   %xmm2, %rax                 # rax = low lane of carry = running sum
                                        # (correctly 0 if vector loop never ran)

# ---- scalar tail: while (i < n) handle remaining 0..3 elements ----
.Ltail_loop:
    cmpq    %rdi, %rcx
    jge     .Ldone
    addq    (%rsi,%rcx,8), %rax         # running sum += a[i]
    movq    %rax, (%rdx,%rcx,8)         # out[i] = running sum
    incq    %rcx
    jmp     .Ltail_loop

.Ldone:
    vzeroupper                          # clean upper ymm state before returning
    ret
    .size prefix_sum, .-prefix_sum

# ---- read-only constant: lane mask {0, 0, -1, -1} ----
    .section .rodata
    .p2align 5
.Lmask:
    .quad   0, 0, -1, -1

    .section .note.GNU-stack,"",@progbits
