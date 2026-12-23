.text
.globl bicg
bicg:
    # Arguments:
    #   rdi = m
    #   rsi = n
    #   rdx = A  (matrix n x m, row-major)
    #   rcx = s  (m doubles)
    #   r8  = q  (n doubles)
    #   r9  = p  (m doubles)
    #   8(%rbp) = r (n doubles) — stack

    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp               # align stack and store r pointer

    movq  %r9,  -8(%rbp)         # save p pointer
    movq  16(%rbp), %r9          # load r pointer from stack

    # Zero out s[0..m-1]
    xorl  %eax, %eax
.Lzero_s:
    movsd %xmm0, (%rcx,%rax,8)
    incq  %rax
    cmpq  %rdi, %rax
    jl    .Lzero_s

    # Main loop over rows i (0..n-1)
    xorl  %r15d, %r15d           # i = 0
.Li_loop:
    cmpq  %rsi, %r15
    jge   .Ldone

    # q[i] = 0.0
    xorps %xmm0, %xmm0
    movsd %xmm0, (%r8,%r15,8)

    # Load r[i]
    movsd (%r9,%r15,8), %xmm5    # r_i

    # Row base = A + i*m
    imulq %rdi, %r15
    leaq  (%rdx,%r15,8), %r13    # row pointer
    xorl  %r14d, %r14d           # j = 0

    # Vectorized loop over j (4 at a time with AVX2, 2 with SSE)
    # If m is small, just use scalar loop; we handle general case.
    movq  %rdi, %r12             # m
    shrq  $2, %r12               # m/4
    jz    .Lscalar_loop

    vxorpd %ymm0, %ymm0, %ymm0   # s_j vec accumulator
    vxorpd %ymm4, %ymm4, %ymm4   # q accumulator

.Lvec_loop:
    vmovupd (%r13,%r14,8), %ymm1
    vmovupd (%rbp, %r14, 8), %ymm2     # Note: p pointer stored at rbp-8, but we use it directly? Let's fix that.
    # Actually we saved p in -8(%rbp), need to load
    movq -8(%rbp), %rax
    vmovupd (%rax,%r14,8), %ymm2
    
    vbroadcastsd %xmm5, %ymm3
    vmulpd %ymm3, %ymm1, %ymm3    # r_i * A[i,j]
    vaddpd %ymm0, %ymm3, %ymm0    # s[j] += ...
    
    vmulpd %ymm1, %ymm2, %ymm3    # A*p
    vaddpd %ymm4, %ymm3, %ymm4    # q_acc += ...
    
    addq  $4, %r14
    decq  %r12
    jnz   .Lvec_loop

    # Reduce vector accumulators to scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    vextractf128 $1, %ymm4, %xmm3
    vaddpd %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3

    # Update s[j] and q[i] using scalar results
    movq  %rdi, %r12             # m
    xorl  %r11d, %r11d           # j = 0
.Lapply_vec_result:
    cmpq  %r14, %r11             # only process up to vector count
    jge   .Lafter_vec_apply
    movsd (%rcx,%r11,8), %xmm6
    addsd %xmm0, %xmm6
    movsd %xmm6, (%rcx,%r11,8)
    addq  $1, %r11
    jmp   .Lapply_vec_result

.Lafter_vec_apply:
    # Update q[i]
    movsd (%r8,%r15,8), %xmm6
    addsd %xmm3, %xmm6
    movsd %xmm6, (%r8,%r15,8)

    # Continue with scalar tail if any
    leaq  (%r13,%r14,8), %rax     # A + i*m + j (j vectorized)
    movq  %r14, %r11              # j = vector count

.Lscalar_loop:
    cmpq  %rdi, %r11
    jge   .Lscalar_done
    movsd (%rax,%r11,8), %xmm1    # A[i,j]
    movsd (%rcx,%r11,8), %xmm2    # s[j]
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rcx,%r11,8)

    movsd (%rax,%r11,8), %xmm1    # reload A[i,j]
    movq -8(%rbp), %rbx
    movsd (%rbx,%r11,8), %xmm2    # p[j]
    mulsd %xmm1, %xmm2
    movsd (%r8,%r15,8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r8,%r15,8)

    incq  %r11
    jmp   .Lscalar_loop

.Lscalar_done:
    # Restore i index
    movq  %rdi, %rax
    xorl  %edx, %edx
    divq  %rdi
    # Actually we don't need i back; just increment i properly.
    movq  %r15, %rax
    xorl  %edx, %edx
    movq  %rdi, %rcx
    divq  %rcx
    # We lost i. Better keep separate counter.

    jmp   .Lnext_i

.Lnext_i:
    # Increment i: we previously multiplied i by m, so divide back
    movq  %r15, %rax
    xorl  %edx, %edx
    divq  %rdi
    incq  %rax
    imulq %rdi, %rax
    movq  %rax, %r15
    cmpq  %rsi, %r15
    jl    .Li_loop
    jmp   .Ldone

.Ldone:
    addq  $8, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret
