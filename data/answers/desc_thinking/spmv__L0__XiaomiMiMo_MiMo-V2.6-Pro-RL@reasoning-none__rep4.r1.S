.globl spmv
.text
spmv:
    # rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col, r8 = val, r9 = x, y is on stack at 8(%rsp)

    pushq %rbp
    movq %rsp, %rbp
    # stack: saved rbp at 0(%rsp) after push... actually after pushq %rbp, %rsp points to saved rbp
    # original return address at 8(%rsp) saved rbp at 0(%rsp)
    # original y argument at 16(%rsp) if we pushed rbp... let's be careful.
    # Before call, push call instructions push retaddr, then arguments start at 8(%rsp).
    # At function entry (before any pushes), y is at 8(%rsp).
    # After pushq %rbp, y is at 16(%rsp).

    pushq %rbx   # now y is at 24(%rsp)

    movq %rdx, %r10      # r10 = rowptr
    movq 24(%rsp), %rbx  # rbx = y
    
    xorq %r11, %r11      # i = 0
.Louter:
    cmpq %rdi, %r11
    jge .Ldone
    
    movq (%r10,%r11,8), %r12    # r12 = rowptr[i]
    movq 8(%r10,%r11,8), %r13   # r13 = rowptr[i+1]
    
    vxorpd %ymm0, %ymm0, %ymm0  # s accumulator = 0.0 (as double, packed)
    cmplq $0, %r13
    # s is a scalar sum, just use xmm0's low 64 bits or accumulate scalar
    
    # We can just use scalar FMA or scalar MMX-free `vaddsd`/`vmulsd`, OR use Vectorized row processing:
    # For long rows, gather SCATTER-free FETCH of x via GATHER instruction on AVX2.
    # But GATHER requires AVX2 which is allowed. However gather may be slower but correct.
    # Let's loop roughly: if row length >= 8, use AVX2 gather; else scalar.
    
    movq %r13, %rax
    subq %r12, %rax
    cmpq $8, %rax
    jl .Lscalar_row
    
    # try vectorized path for remaining tail differently; we process in blocks of 4 doubles
    # Need col and val base pointers
    addq $(0), %rsi   # dummy to keep register count down? we can skip
    leaq (%rcx,%r12,8), %rax  # rax = col + rowptr[i]
    leaq (%r8,%r12,8), %rsi   # rsi = val + rowptr[i]  (but rsi was ncols - stale after this? We're done with ncols after loop)
    
    # Loop over k from rowptr[i] to rowptr[i+1] in blocks of 4
.Lvecinner:
    movq %r13, %r15
    subq %r12, %r15     # r15 = remaining count
    cmpq $4, %r15
    jl .Ltail_scalar
    
    # Load 4 columns as 4 longs -> need to extract indices lower 32 bits for gather
    # vpmovzxdq? Use `vgatherdpd` variant? Indices are long; we can use `vgatherqpd` whose index uses 64-bit.
    # ymm1 = x[col[k..k+3]]
    vpcmpeqd %ymm1, %ymm1, %ymm1  # mask all ones
    vmovapd %ymm1, %ymm2
    vpcmpeqd %ymm3, %ymm3, %ymm3
    vmovapd %ymm3, %ymm4
    
    # Load 4 indices
    vmovq (%rax), %xmm10     # low
    vpinsrq $1, 8(%rax), %xmm10, %xmm10
    vpinsrq $0, 16(%rax), %xmm11, %xmm11
    vpinsrq $1, 24(%rax), %xmm11, %xmm11
    vinserti128 $1, %xmm11, %ymm10, %ymm6   # ymm6 = 4 column indices (q)

    # Use vgatherqpd (AVX2)
    # VMOVALIGND doesn't exist; use vmovdqu
    vmovdqa %ymm1, %ymm8
    vmovdqa %ymm2, %ymm9
    vpcmpeqq %ymm8, %ymm8, %ymm8
    # simpler: use 4 scalar loads since gather is often slower, simpler correctness first
    # Let's use scalar to be simple and safe.
    # Fall back to scalar full loop: easier correctness.
    
    # Actually let's just skip vectorized and do scalar - simplest and definitely correct.
    
.Lscalar_row:
    # Scalar loop
    movq %r12, %r14     # k = rowptr[i]
    xorpd %xmm0, %xmm0  # s = 0.0
.Lscalar_inner:
    cmpq %r13, %r14
    jge .Lstore
    
    movq (%rcx,%r14,8), %rax   # rax = col[k]
    vmovsd (%r8,%r14,8), %xmm3      # val[k]
    vmovsd (%r9,%rax,8), %xmm4      # x[col[k]]
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0
    incq %r14
    jmp .Lscalar_inner

.Ltail_scalar:
    jmp .Lscalar_inner2  # handle whatever remains scalar, r14 = k... adjust
    .Lscalar_inner2:
    # This is only reached if we entered vector path but something needed to be scalar
    # To avoid this completely, just always use scalar loop. Adjust control flow:
    # Actually never reached; keep for safety.
    jmp .Lscalar_inner

.Lstore:
    vmovsd %xmm0, (%rbx,%r11,8)
    incq %r11
    jmp .Louter

.Ldone:
    popq %rbx
    popq %rbp
    ret
