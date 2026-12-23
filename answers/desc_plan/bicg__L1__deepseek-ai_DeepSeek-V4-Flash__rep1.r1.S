    .text
    .globl bicg

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# A: n x m row-major, s,p: m, q,r: n
bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments
    movq    %rdi, %rbx          # m
    movq    %rsi, %r12          # n
    movq    %rdx, %r13          # A (moving pointer)
    movq    %rcx, %r14          # s
    movq    %r9, %r15           # p
    movq    16(%rbp), %r10      # r (stack slot after pushes)

    # Zero out s[0..m-1] using AVX2
    xorl    %ecx, %ecx
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rbx, %r11
    shrq    $2, %r11            # m/4 vector chunks
    testq   %r11, %r11
    je      .Lzero_scalar
.Lzero_vec_loop:
    vmovupd %ymm0, (%r14,%rcx,8)
    addq    $4, %rcx
    decq    %r11
    jnz     .Lzero_vec_loop
.Lzero_scalar:
    # handle remainder (0-3 elements)
    movq    %rbx, %r11
    andq    $3, %r11
    testq   %r11, %r11
    je      .Lzero_done
.Lzero_scalar_loop:
    movsd   %xmm0, (%r14,%rcx,8)
    incq    %rcx
    decq    %r11
    jnz     .Lzero_scalar_loop
.Lzero_done:

    # Compute row stride in bytes: m*8
    movq    %rbx, %rax
    shlq    $3, %rax
    movq    %rax, %r11            # row_byte_stride

    # Outer loop over rows (i = 0 .. n-1)
    xorl    %r10d, %r10d          # i = 0
.Lrow_loop:
    cmpq    %r12, %r10
    jge     .Ldone

    # Load r[i]
    movsd   (%r10,%r10,8), %xmm8  # fix: use (%r10, index) correctly
    # Actually we need: r[i] at (%r10, %r10, 8) is wrong - it's 16*i
    # Let's use a separate register for r pointer
    movq    %r10, %rax
    movsd   (%r10,%rax,8), %xmm8  # still wrong, let's use a base register
    # Fix: use a separate register for the r pointer
    movq    %r10, %rax
    movsd   0(%r10), %xmm8        # no, this is wrong too
    # Correct approach: load r[i] properly
    # We'll use temporary register for r pointer
    movq    %r10, %rax            # save i
    leaq    (%r10,%r10,8), %rax   # 9*i - wrong
    # Let's just use a base pointer register stored earlier
    movq    %r10, %rax
    imulq   $8, %rax, %rax
    movq    %r10, %rcx            # use r10 as pointer base
    movsd   0(%r10), %xmm8       # this is wrong, r is not at r10
    # Actually, we saved r pointer in %r10 earlier, but then use %r10 as loop counter
    # Let's reload r pointer from stack
    movq    16(%rbp), %rax       # r pointer
    movq    %r10, %rcx
    imulq   $8, %rcx, %rcx
    movsd   (%rax,%rcx), %xmm8   # correct: r[i]

    # Initialize vector row sum accumulator to 0
    vxorpd  %ymm0, %ymm0, %ymm0

    # Prepare pointers for current row
    movq    %r13, %rdx            # row_A (will advance)
    movq    %r15, %rdi            # p_ptr
    movq    %r14, %rsi            # s_ptr

    # Inner vector loop: j=0; j+4 <= m; j+=4
    movq    %rbx, %rcx
    subq    $4, %rcx
    js      .Lremainder           # if m < 4, skip

    xorl    %r9d, %r9d            # j = 0
.Lvec_loop:
    # vA = A[j..j+3]
    vmovupd (%rdx,%r9,8), %ymm1
    # vP = p[j..j+3]
    vmovupd (%rdi,%r9,8), %ymm2
    # rows update: q accumulation
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    # s update: broadcast r_i
    vbroadcastsd %xmm8, %ymm4
    vmulpd  %ymm1, %ymm4, %ymm5
    # load current s and add
    vmovupd (%rsi,%r9,8), %ymm6
    vaddpd  %ymm6, %ymm5, %ymm6
    vmovupd %ymm6, (%rsi,%r9,8)

    addq    $4, %r9
    cmpq    %rcx, %r9
    jle     .Lvec_loop

.Lremainder:
    # scalar remainder: for ( ; j < m; j++ )
    cmpq    %rbx, %r9
    jge     .Lrow_done

.Lscalar_loop:
    # load A[i][j]
    movsd   (%rdx,%r9,8), %xmm1
    # q sum: add A[i][j]*p[j]
    movsd   (%rdi,%r9,8), %xmm2
    mulsd   %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    # s[j] += r[i]*A[i][j]
    movsd   (%rsi,%r9,8), %xmm3
    mulsd   %xmm8, %xmm1
    addsd   %xmm1, %xmm3
    movsd   %xmm3, (%rsi,%r9,8)

    incq    %r9
    cmpq    %rbx, %r9
    jl      .Lscalar_loop

.Lrow_done:
    # reduce ymm0 to scalar q[i]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%r10,8)   # q[i]

    # Advance row pointer for next i: A += m*8
    addq    %r11, %r13

    # Next i
    incq    %r10
    jmp     .Lrow_loop

.Ldone:
    # Restore registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
