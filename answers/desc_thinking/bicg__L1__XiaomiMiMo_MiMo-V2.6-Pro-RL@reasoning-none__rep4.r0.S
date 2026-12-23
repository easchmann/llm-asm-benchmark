    .text
    .globl bicg
bicg:
    # arguments (SysV):
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, stack = r
    movq    %rsp, %r15
    andq    $-32, %rsp        # align stack to 32 bytes
    pushq   %r15              # keep original rsp (also keeps alignment: 32k + 8)
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    # after pushes: rsp = 32k + 8 - 5*8 = 32k - 32 -> aligned again

    movq    %rdi, %rbx        # m
    movq    %rsi, %rbp        # n
    movq    %rdx, %r12        # A
    movq    %rcx, %r13        # s
    movq    %r8,  %r14        # q
    movq    %r9,  %r10        # p  (r10 used early only)

    movq    8(%r15), %r11     # r  (stack arg)
    movq    %r11, %r15        # r  -> r15 for the loop (callee-saved)

    # ---- zero s: length = 8*m bytes
    movq    %rdi, %rdi        # m already in rbx
    movq    %rbx, %rax
    shlq    $3, %rax          # bytes
    movq    %r13, %rdi
    movq    $0, %rsi
    movq    %rax, %rdx
    # inline memset: zero 32-byte chunks then tail
    # use rax/rdi/rcx temporaries
    movq    %rax, %rcx
    movq    %r13, %rdi
    xorq    %rax, %rax
    vpxor   %ymm0, %ymm0, %ymm0
    movq    %rcx, %rdx
    shrq    $5, %rDX          # rdx = bytes / 32
    jz      .Lzero_tail
.Lzero_loop:
    vmovdqu %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %rDX
    jnz     .Lzero_loop
.Lzero_tail:
    movq    %rcx, %rDX
    andq    $31, %rDX
    jz      .Lzero_done
.Lzero_tail_loop:
    movb    $0, (%rdi)
    incq    %rdi
    decq    %rDX
    jnz     .Lzero_tail_loop
.Lzero_done:

    testq   %rbp, %rbp
    jz      .Lret             # n==0 (shouldn't happen since >=1)

    xorq    %rcx, %rcx        # i = 0

.Lrow_loop:
    # base pointers for row i
    movq    %rcx, %rax
    imulq   %rbx, %rax        # rax = i*m
    leaq    (%r12,%rax,8), %r8   # Ai = A + (i*m)*8
    movq    %r10, %r9            # p  (recomputed from r10 = p)

    # ---- first pass: q[i] = sum_j A[i][j]*p[j]
    vxorpd  %ymm1, %ymm1, %ymm1     # acc_lo
    vxorpd  %ymm2, %ymm2, %ymm2     # acc_hi
    xorq    %rax, %rax                # j
    movq    %rbx, %rsi
    shrq    $2, %rsi                  # count of 4-iteration chunks
    jz      .Lq_tail

.Lq_loop:
    vmovupd 0(%r8,%rax,8), %ymm3
    vmovupd 0(%r9,%rax,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $4, %rax
    decq    %rsi
    jnz     .Lq_loop

.Lq_tail:
    movq    %rbx, %rsi
    andq    $3, %rsi
    jz      .Lq_reduce
.Lq_tail_loop:
    movsd   0(%r8,%rax,8), %xmm3
    mulsd   0(%r9,%rax,8), %xmm3
    addsd   %xmm3, %xmm1
    incq    %rax
    decq    %rsi
    jnz     .Lq_tail_loop

.Lq_reduce:
    # ymm1 = 4 doubles. Reduce horizontally.
    vextractf128 $1, %ymm1, %xmm3     # high two
    vaddpd  %xmm3, %xmm1, %xmm1       # sum of two pairs
    vunpcklpd %xmm1, %xmm1, %xmm3     # duplicate low to high
    vaddsd  %xmm3, %xmm1, %xmm1       # final sum

    movsd   %xmm1, (%r14,%rcx,8)      # q[i] = sum

    # ---- second pass: s[j] += r[i] * A[i][j]
    movsd   (%r15,%rcx,8), %xmm6      # r[i]
    # broadcast r[i] to ymm6
    vunpcklpd %xmm6, %xmm6, %xmm6     # (r, r, x, x)
    vinsertf128 $1, %xmm6, %ymm6, %ymm6  # (r, r, r, r)

    xorq    %rax, %rax                # j
    movq    %rbx, %rsi
    shrq    $2, %rsi                  # chunks of 4
    jz      .Ls_tail

.Ls_loop:
    vmovupd (%r13,%rax,8), %ymm4      # s[j..j+3]
    vmovupd 0(%r8,%rax,8), %ymm3      # A[i][j..j+3]
    vmulpd  %ymm6, %ymm3, %ymm3       # r[i]*A[i][j]
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rax,8)
    addq    $4, %rax
    decq    %rsi
    jnz     .Ls_loop

.Ls_tail:
    movq    %rbx, %rsi
    andq    $3, %rsi
    jz      .Ls_done
.Ls_tail_loop:
    movsd   0(%r8,%rax,8), %xmm3
    mulsd   %xmm6, %xmm3
    movsd   (%r13,%rax,8), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%r13,%rax,8)
    incq    %rax
    decq    %rsi
    jnz     .Ls_tail_loop

.Ls_done:
    incq    %rcx
    cmpq    %rbp, %rcx
    jl      .Lrow_loop

.Lret:
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    popq    %rsp              # restore original rsp (stored in stack earlier? ->
                              # actually this restores to value pushed by pushq %r15)
    ret
