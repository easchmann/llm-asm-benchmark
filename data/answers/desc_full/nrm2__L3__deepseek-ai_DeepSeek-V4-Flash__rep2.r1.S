.globl nrm2
.text

# double nrm2(long n, const double *x)
# rdi = n, rsi = x

nrm2:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp          # align stack to 16 bytes (after 6 pushes = 48, plus 8 = 56 -> 64)

    # Use r8 = n, r9 = x for scratch
    movq %rdi, %r8
    movq %rsi, %r9

    # Accumulate in 4 ymm registers
    vxorpd %ymm0, %ymm0, %ymm0   # sum0 = 0 (lanes 0-3)
    vxorpd %ymm1, %ymm1, %ymm1   # sum1 = 0 (lanes 4-7)
    vxorpd %ymm2, %ymm2, %ymm2   # sum2 = 0 (lanes 8-11)
    vxorpd %ymm3, %ymm3, %ymm3   # sum3 = 0 (lanes 12-15)

    # Compute number of 16-double blocks: r10 = n / 16
    movq %r8, %r10
    shrq $4, %r10           # divide by 16

    # Main loop over full 16-double blocks
    xorl %eax, %eax         # i = 0 (offset in doubles)
    testq %r10, %r10
    jz .Ltail

.Lblock_loop:
    vmovupd (%r9,%rax,8), %ymm4      # x[i..i+3]
    vmovupd 32(%r9,%rax,8), %ymm5    # x[i+4..i+7]
    vmovupd 64(%r9,%rax,8), %ymm6    # x[i+8..i+11]
    vmovupd 96(%r9,%rax,8), %ymm7    # x[i+12..i+15]

    vfmadd231pd %ymm4, %ymm4, %ymm0
    vfmadd231pd %ymm5, %ymm5, %ymm1
    vfmadd231pd %ymm6, %ymm6, %ymm2
    vfmadd231pd %ymm7, %ymm7, %ymm3

    addq $16, %rax
    decq %r10
    jnz .Lblock_loop

    # Combine the four ymm accumulators
    vaddpd %ymm0, %ymm1, %ymm0
    vaddpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm0, %ymm2, %ymm0
    # Now ymm0 has 4 partial sums: [s0, s1, s2, s3]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0
    # xmm0 now has [s0+s2, s1+s3]
    vhaddpd %xmm0, %xmm0, %xmm0
    # xmm0[0] = total sum from main loop, xmm0[1] duplicate
    # Keep xmm0[0] as running total

.Ltail:
    # rcx = remaining elements = n - (16 * floor(n/16))
    movq %r8, %rcx
    andq $15, %rcx         # rcx = n % 16

    xorl %edx, %edx        # j = 0 (relative to tail start)
    vxorpd %xmm5, %xmm5, %xmm5   # tail accumulator

.Ltail_loop:
    cmpq %rcx, %rdx
    jge .Ltail_done
    # load element x[i + j]
    leaq (%rax,%rdx), %r11
    movsd (%r9,%r11,8), %xmm6
    vmulsd %xmm6, %xmm6, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    incq %rdx
    jmp .Ltail_loop

.Ltail_done:
    # Combine main total (xmm0[0]) with tail sum (xmm5[0])
    vaddsd %xmm5, %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0   # sqrt

    # Restore stack and registers
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size nrm2, .-nrm2
