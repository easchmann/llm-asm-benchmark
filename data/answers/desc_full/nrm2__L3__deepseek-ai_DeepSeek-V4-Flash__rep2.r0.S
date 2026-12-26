.globl nrm2
.text

# double nrm2(long n, const double *x)
# rdi = n, rsi = x

nrm2:
    # Save callee-saved registers we use
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp          # align stack to 16 bytes (after 6 pushes = 48, plus 8 = 56 -> 64)

    # We'll accumulate in 4 accumulators for AVX2. For scalar tail, use xmm0.
    vxorpd %ymm0, %ymm0, %ymm0   # sum0 = 0 (lanes 0-3)
    vxorpd %ymm1, %ymm1, %ymm1   # sum1 = 0 (lanes 4-7)
    vxorpd %ymm2, %ymm2, %ymm2   # sum2 = 0 (lanes 8-11)
    vxorpd %ymm3, %ymm3, %ymm3   # sum3 = 0 (lanes 12-15)

    # We'll process 16 doubles per iteration using 4 ymm registers.
    # Each ymm holds 4 doubles.
    movq %rdi, %rcx              # rcx = n
    movq %rsi, %rdx              # rdx = x
    xorl %eax, %eax              # i = 0

    # Check if n >= 16
    cmpq $16, %rcx
    jl .Ltail

    # Main loop: process 16 doubles (4 ymm) per iteration.
.Lloop:
    vmovupd (%rdx,%rax,8), %ymm4      # x[i..i+3]
    vmovupd 32(%rdx,%rax,8), %ymm5    # x[i+4..i+7]
    vmovupd 64(%rdx,%rax,8), %ymm6    # x[i+8..i+11]
    vmovupd 96(%rdx,%rax,8), %ymm7    # x[i+12..i+15]

    vfmadd231pd %ymm4, %ymm4, %ymm0  # sum0 += x[i..i+3]^2
    vfmadd231pd %ymm5, %ymm5, %ymm1  # sum1 += x[i+4..i+7]^2
    vfmadd231pd %ymm6, %ymm6, %ymm2  # sum2 += x[i+8..i+11]^2
    vfmadd231pd %ymm7, %ymm7, %ymm3  # sum3 += x[i+12..i+15]^2

    addq $16, %rax
    cmpq %rax, %rcx
    jge .Lloop

    # Combine the four ymm accumulators into one
    vaddpd %ymm0, %ymm1, %ymm0
    vaddpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm0, %ymm2, %ymm0
    # Now ymm0 has 4 partial sums. Need horizontal sum.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0
    # Now xmm0 has 2 doubles: sum of lanes 0+2 and sum of lanes 1+3
    vhaddpd %xmm0, %xmm0, %xmm0   # xmm0 = (s0+s1, s2+s3) but we need total
    # Actually vhaddpd: xmm0[0] = xmm0[0]+xmm0[1], xmm0[1] = xmm0[2]+xmm0[3]
    # After vextract, we have s0+s2 in xmm0[0] and s1+s3 in xmm0[1]
    # vhaddpd will produce total in xmm0[0] and also in xmm0[1] (duplicate)
    # We'll keep xmm0[0]
    # Now we have total sum in xmm0[0]. But rcx = n, we might have processed extra? 
    # Actually main loop processes floor(n/16)*16, but we may have processed up to n-1? 
    # We used loop until i >= n, so we processed ceil(n/16)*16? No, we check before loop: cmpq %rax, %rcx; jge .Lloop
    # So we processed in blocks of 16 while (i+15) < n? Actually we process if i <= n-16? No, condition is i < n? 
    # We used cmpq %rax, %rcx; jge .Lloop means continue while i <= n? Wait: rcx=n, rax=i. 
    # jge jumps if n >= i? Actually jge is signed greater or equal. For unsigned we'd use jae. But n and i are non-negative, so fine.
    # This loop continues while i <= n? Let's test: if i=0, n=16: 16>=0 -> true, process i=0..15, then i=16, n=16: 16>=16 -> true? That would process i=16..31 out of bounds!
    # That's a bug. Need to use jae for unsigned and condition i+15 < n. Let's fix.
    # I'll restructure: use r8 = n, and loop while i <= n-16? Better to compute number of 16-blocks.
    # I'll rewrite with standard approach: count = n / 16, process that many, then tail.
    # But since we already wrote, let's correct.

    # Actually, we need to process only full 16-double blocks. So we should compute n/16.
    # Let me rewrite from scratch.

    # Since the answer must be correct, I'll redo with proper loops.

    # Function starts here:
    # We'll use: rdi=n, rsi=x
    # r8 = n, r9 = x
    # We'll use r10 as counter, r11 as limit for main loop.

    # I'll recode:

nrm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    movq %rdi, %r8          # n
    movq %rsi, %r9          # x
    xorl %eax, %eax         # i = 0

    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    # Compute number of 16-double blocks: r10 = n / 16
    movq %r8, %r10
    shrq $4, %r10           # divide by 16

    # Loop over blocks
    testq %r10, %r10
    jz .Ltail

.Lblock_loop:
    vmovupd (%r9,%rax,8), %ymm4
    vmovupd 32(%r9,%rax,8), %ymm5
    vmovupd 64(%r9,%rax,8), %ymm6
    vmovupd 96(%r9,%rax,8), %ymm7

    vfmadd231pd %ymm4, %ymm4, %ymm0
    vfmadd231pd %ymm5, %ymm5, %ymm1
    vfmadd231pd %ymm6, %ymm6, %ymm2
    vfmadd231pd %ymm7, %ymm7, %ymm3

    addq $16, %rax
    decq %r10
    jnz .Lblock_loop

    # Combine four ymm accumulators
    vaddpd %ymm0, %ymm1, %ymm0
    vaddpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm0, %ymm2, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0   # now xmm0 = (a+b, c+d) where a,b,c,d are lanes
    # Actually after vextract, xmm0 = lanes 0,1 (sum0[0],sum0[1]) and xmm1 = lanes 2,3
    # vaddpd gives xmm0 = (sum0[0]+sum0[2], sum0[1]+sum0[3]) - good.
    vhaddpd %xmm0, %xmm0, %xmm0  # xmm0[0] = sum of both, xmm0[1] duplicated
    # We'll keep xmm0[0] as total.

    # Now handle tail: remaining elements from i*8 to n*8? 
    # i = rax is multiple of 16. Remaining = n - i.
    movq %r8, %rcx
    subq %rax, %rcx          # rcx = remaining

.Ltail:
    # rcx has remaining count (maybe 0). We'll process scalar loop.
    xorl %edx, %edx          # j = 0 relative to remaining
    vxorpd %xmm4, %xmm4, %xmm4  # scalar sum accumulator (for tail) - but we already have partial sum in xmm0[0]
    # But we need to combine with tail. We'll accumulate tail in xmm5.
    vxorpd %xmm5, %xmm5, %xmm5

.Ltail_loop:
    cmpq %rcx, %rdx
    jge .Ltail_done
    # load x[i + j] (since i is base offset)
    movsd (%r9,%rax,8), %xmm6   # but rax is already multiple of 16, and we use rax for index offset
    # Actually we need to use rax (already at end of main loop) + rdx
    leaq (%rax,%rdx), %r11
    movsd (%r9,%r11,8), %xmm6
    vmulsd %xmm6, %xmm6, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    incq %rdx
    jmp .Ltail_loop

.Ltail_done:
    # Combine total from main loop (in xmm0[0]) with tail sum (xmm5[0])
    vaddsd %xmm5, %xmm0, %xmm0   # xmm0[0] = total sum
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
