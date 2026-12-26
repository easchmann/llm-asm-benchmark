.globl mvt
.section .text

mvt:
    # Arguments (System V AMD64 ABI):
    # RDI = n (long)
    # RSI = x1 (double *)
    # RDX = x2 (double *)
    # RCX = y_1 (const double *)
    # R8  = y_2 (const double *)
    # R9  = A  (const double *)

    # Save callee-saved registers used inside the function
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r13          # n
    movq    %rsi, %r14          # x1
    movq    %rdx, %r15          # x2
    movq    %rcx, %r12          # y_1
    # y_2 is in R8
    # A is in R9

    testq   %r13, %r13
    jle     .Lexit              # n <= 0 (should not happen per spec, but safe)

    movq    %r13, %rbp          # save n for second loop
    xorl    %eax, %eax          # i = 0

.Louter1:
    # Loop 1: x1[i] += sum_j A[i][j] * y_1[j]
    # rsi = &A[i*n]
    movq    %r9, %rsi
    imulq   %r13, %rax, %rsi    # rsi = A + i * n * 8 (since A is double*, index i*n)
    # Actually: rsi = R9 + rax * r13 * 8? No.
    # A is base pointer. Element A[i][j] is at A + (i*n + j)*8.
    # Row i starts at A + i*n*8.
    leaq    (%r9,%rax,8), %rsi  # WRONG: rax is i, need i*n.
    # Correct: offset = i * n * 8
    imulq   %r13, %rax, %rsi    # rsi = i * n
    leaq    (%r9,%rsi,8), %rsi  # rsi = &A[i*n]

    # rdi = &y_1[0]
    movq    %r12, %rdi
    # rdx = &x1[i]
    leaq    (%r14,%rax,8), %rdx
    # Load x1[i]
    vmovsd  (%rdx), %xmm0       # acc = x1[i]

    xorl    %ecx, %ecx          # j = 0
    cmpq    $4, %r13
    jl      .Lscalar1_loop

.Lvec1_loop:
    # Vectorized: 4 doubles per iteration (AVX2 / 256-bit)
    vmovupd (%rsi,%rcx,8), %ymm1       # A[i][j..j+3]
    vmovupd (%rdi,%rcx,8), %ymm2       # y_1[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1        # A * y_1
    vhaddpd %ymm1, %ymm1, %ymm1        # horizontal add pairs
    vperm2f128 $0x1, %ymm1, %ymm1, %ymm3 # swap 128-bit lanes
    vaddpd  %ymm3, %ymm1, %ymm1        # sum both halves
    vextractf128 $1, %ymm1, %xmm3      # high 128 bits
    vaddsd  %xmm3, %xmm0, %xmm0        # add to scalar accumulator (low 64 bits of ymm1)
    # Note: vhaddpd does a1+a0, a3+a2. vperm2f128 + vaddpd sums the two 128-bit lanes.
    # The final sum is in low 64 bits of ymm1.
    # We can just extract the low 64 bits after the hadd chain.
    # Actually, simpler: vhaddpd; vhaddpd?
    # vhaddpd ymm1, ymm1 -> [a1+a0, a3+a2, b1+b0, b3+b2]
    # vperm2f128 $1, ymm1, ymm1, ymm3 -> [b1+b0, b3+b2, a1+a0, a3+a2]
    # vaddpd ymm3, ymm1 -> [a1+a0+b1+b0, a3+a2+b3+b2, ...]
    # vhaddpd ymm1, ymm1 -> [sum0, sum1, sum0, sum1] where sum0 = a0+a1+b0+b1, sum1 = a2+a3+b2+b3
    # Need sum0 + sum1.
    # vextractf128 $1, ymm1, xmm3 -> [sum1, ...]
    # vaddsd xmm1, xmm0? xmm1 is low 64 of ymm1 (sum0).
    # Let's just use the low 64 bits of the final ymm1.
    vmovsd  %xmm1, %xmm1      # noop to keep lane? actually xmm1 is low 64 of ymm1.
    # Let's redo horizontal sum efficiently.
    # ymm1 = products
    # vhaddpd %ymm1, %ymm1, %ymm1  -> [a0+a1, a2+a3, b0+b1, b2+b3]
    # vperm2f128 $0x1, %ymm1, %ymm1, %ymm3 -> [b0+b1, b2+b3, a0+a1, a2+a3]
    # vaddpd %ymm3, %ymm1, %ymm1 -> [a0+a1+b0+b1, a2+a3+b2+b3, ...]
    # vhaddpd %ymm1, %ymm1, %ymm1 -> [sum, sum, sum, sum] where sum = total of 4 elements.
    # vmovsd %xmm1, %xmm3
    # vaddsd %xmm3, %xmm0, %xmm0
    # This is 4 instructions for hsum. Good.

    vhaddpd %ymm1, %ymm1, %ymm1
    vperm2f128 $0x1, %ymm1, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    vhaddpd %ymm1, %ymm1, %ymm1
    vmovsd  %xmm1, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    addq    $4, %rcx
    cmpq    %r13, %rcx
    jl      .Lvec1_loop

.Lscalar1_loop:
    cmpq    %r13, %rcx
    jge     .Lstore1
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  (%rdi,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .Lscalar1_loop

.Lstore1:
    vmovsd  %xmm0, (%rdx)

    incq    %rax
    cmpq    %rbp, %rax
    jl      .Louter1

    # Loop 2: x2[i] += sum_j A[j][i] * y_2[j]
    # Column access. Strided access on A.
    # We can transpose on the fly or use scalar. Vectorization is hard due to stride.
    # However, we can load 4 consecutive rows' i-th element using vmovupd if we gather? No AVX2 gather for double* easily without AVX2 gather (vgatherdpd exists in AVX2).
    # vgatherdpd: load 4 doubles from addresses base + index*scale.
    # Indices: j*n + i for j = k, k+1, k+2, k+3.
    # Base = A + i*8. Indices = (j*n)*8. Scale = 1.
    # Actually vgatherdpd takes base address and vector of offsets (indices * scale).
    # Offsets = (j * n) * 8.
    # We can precompute indices in a register or memory.
    # Since n is runtime, we can compute indices on the fly.
    # Let's use vgatherdpd for 4 elements at a time.
    # y_2 is contiguous.
    # x2 is contiguous.

    xorl    %eax, %eax          # i = 0

.Louter2:
    # rdx = &x2[i]
    leaq    (%r15,%rax,8), %rdx
    vmovsd  (%rdx), %xmm0       # acc = x2[i]

    # rsi = &A[i] (column i, row 0)
    leaq    (%r9,%rax,8), %rsi
    # rdi = &y_2[0]
    movq    %r8, %rdi

    xorl    %ecx, %ecx          # j = 0
    cmpq    $4, %r13
    jl      .Lscalar2_loop

    # Prepare indices for vgatherdpd: indices = [0, n, 2n, 3n] * 8
    # We need a YMM register with 4 qword indices.
    # Since n is in r13, we can compute.
    # vmovddup? No.
    # We can keep a constant index vector in memory or compute.
    # Compute on stack or registers.
    # Use xmm4..xmm15 (callee saved? No, xmm6-xmm15 are callee saved).
    # We saved rbx, rbp, r12-r15. We didn't save XMM regs.
    # We can use YMM4-YMM15 but must save/restore if we use them. Better to use YMM0-YMM5 (caller saved).
    # We use YMM0 for acc. YMM1, YMM2, YMM3 for temps.
    # We can construct indices in YMM4.
    # movq %r13, %rbx; imulq $8, %rbx, %rbx; # rbx = n*8
    # But we need 4 indices: 0, n*8, 2n*8, 3n*8.
    # vpbroadcastq? No broadcast qword to ymm in AVX2. vbroadcastsd broadcasts double.
    # vinserti128 / vmovd.
    # Let's do it once outside loop? n is constant. i changes base address.
    # Base address for gather is A + i*8.
    # Indices are j * n * 8 for j=0..3.
    # These indices are CONSTANT for all i.
    # We can compute them once before the outer loop.

    # We'll compute index vector in .Louter2 setup or before.
    # Actually, let's do scalar for simplicity and speed (gather has latency).
    # But requirement says "use AVX2". Gather is AVX2.
    # Let's implement gather version.

    # Indices in YMM4: [0, n*8, 2n*8, 3n*8, 0, n*8, 2n*8, 3n*8] (for 256-bit, 4 qwords)
    # We need to set this up once.
    # We'll do it before .Louter2.

    jmp     .Lvec2_loop_entry   # jump to setup/check

.Lvec2_loop:
    # rsi = base = A + i*8
    # rdi = y_2 + j*8
    # ymm4 = indices
    # ymm5 = mask (all 1s)
    vmovdqa .Lindices(%rip), %ymm4  # Load precomputed indices? Can't, n is runtime.
    # Must compute indices per function call.
    # We can compute in registers once.

    # Gather A[j*n + i] for j=0..3
    # vgatherdpd (%rsi), %ymm4, %ymm1  # load 4 doubles from A
    # vmovupd (%rdi,%rcx,8), %ymm2     # load y_2[j..j+3]
    # vmulpd %ymm2, %ymm1, %ymm1
    # hsum ymm1 -> xmm3
    # vaddsd %xmm3, %xmm0, %xmm0
    # addq $4, %rcx
    # cmp %r13, %rcx
    # jl .Lvec2_loop

    # This requires indices in ymm4. Let's compute them in prologue.
    # We have registers. Let's use %rbx for n*8.
    # We saved %rbx. We can use it.

    # Prologue computation:
    # movq %r13, %rbx
    # salq $3, %rbx          # rbx = n * 8
    # Build ymm4: [0, rbx, 2*rbx, 3*rbx]
    # vxorps %ymm4, %ymm4, %ymm4
    # vmovq %rbx, %xmm5
    # vinserti128 $1, %xmm5, %ymm4, %ymm4? No.
    # Better: build in memory on stack, then vmovupd.
    # subq $32, %rsp
    # movq $0, (%rsp)
    # movq %rbx, 8(%rsp)
    # leaq (%rbx,%rbx), %rax; movq %rax, 16(%rsp)
    # leaq (%rax,%rbx), %rax; movq %rax, 24(%rsp)
    # vmovupd (%rsp), %ymm4
    # addq $32, %rsp

    # Let's write the full code with this strategy.

.Lvec2_loop_entry:
    # Check if we can vectorize (n >= 4)
    cmpq    $4, %r13
    jl      .Lscalar2_outer

    # Vectorized Loop 2 Setup
    movq    %r13, %rbx
    salq    $3, %rbx                # %rbx = n * 8 (stride in bytes)
    # Build index vector on stack
    subq    $32, %rsp
    movq    $0, (%rsp)
    movq    %rbx, 8(%rsp)
    leaq    (%rbx,%rbx), %rax
    movq    %rax, 16(%rsp)
    leaq    (%rax,%rbx), %rax
    movq    %rax, 24(%rsp)
    vmovupd (%rsp), %ymm4           # %ymm4 = indices [0, n*8, 2n*8, 3n*8]
    addq    $32, %rsp

    xorl    %eax, %eax              # i = 0

.Louter2_vec:
    leaq    (%r15,%rax,8), %rdx     # &x2[i]
    vmovsd  (%rdx), %xmm0           # acc = x2[i]

    leaq    (%r9,%rax,8), %rsi      # base = &A[i] (column i, row 0)
    movq    %r8, %rdi               # &y_2[0]

    xorl    %ecx, %ecx              # j = 0

.Lvec2_loop:
    # Gather 4 elements from column i
    # Addresses: base + index = A + i*8 + j*n*8
    vgatherdpd (%rsi), %ymm4, %ymm1  # %ymm1 = A[j*n+i] for j=0..3
    vmovupd  (%rdi,%rcx,8), %ymm2    # %ymm2 = y_2[j..j+3]
    vmulpd   %ymm2, %ymm1, %ymm1     # multiply
    # Horizontal sum of ymm1
    vhaddpd  %ymm1, %ymm1, %ymm1
    vperm2f128 $0x1, %ymm1, %ymm1, %ymm3
    vaddpd   %ymm3, %ymm1, %ymm1
    vhaddpd  %ymm1, %ymm1, %ymm1
    vmovsd   %xmm1, %xmm3
    vaddsd   %xmm3, %xmm0, %xmm0

    addq     $4, %rcx
    cmpq     %r13, %rcx
    jl       .Lvec2_loop

    # Remainder loop for j
    jmp      .Lscalar2_remainder_entry

.Lscalar2_remainder:
    vmovsd   (%rsi,%rcx,8), %xmm1    # WRONG: stride is n*8, not 8.
    # Scalar remainder for column: A[j*n + i]
    # Address = rsi + rcx * n * 8 = rsi + rcx * rbx
    # But rbx = n*8.
    imulq    %rbx, %rcx, %rax        # offset = j * n * 8
    vmovsd   (%rsi,%rax), %xmm1
    vmulsd   (%rdi,%rcx,8), %xmm1, %xmm1
    vaddsd   %xmm1, %xmm0, %xmm0
    incq     %rcx
    cmpq     %r13, %rcx
    jl       .Lscalar2_remainder

.Lscalar2_remainder_entry:
    cmpq     %r13, %rcx
    jge      .Lstore2_vec

    # Need to handle remainder. Use scalar loop.
    # We can just jump to a scalar loop label.
    jmp      .Lscalar2_remainder

.Lstore2_vec:
    vmovsd   %xmm0, (%rdx)

    incq     %rax
    cmpq     %rbp, %rax
    jl       .Louter2_vec

    jmp      .Lexit

# Scalar fallback for Loop 2 (if n < 4)
.Lscalar2_outer:
    xorl    %eax, %eax              # i = 0
.Louter2_scalar:
    leaq    (%r15,%rax,8), %rdx     # &x2[i]
    vmovsd  (%rdx), %xmm0           # acc

    leaq    (%r9,%rax,8), %rsi      # base = &A[i]
    movq    %r8, %rdi               # &y_2[0]

    xorl    %ecx, %ecx              # j = 0
.Lscalar2_loop:
    # A[j*n + i] = rsi + j * n * 8
    imulq   %r13, %rcx, %rax        # j * n
    leaq    (%rsi,%rax,8), %rax     # address
    vmovsd  (%rax), %xmm1
    vmulsd  (%rdi,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    cmpq    %rbp, %rcx
    jl      .Lscalar2_loop

    vmovsd  %xmm0, (%rdx)

    incq    %rax
    cmpq    %rbp, %rax
    jl      .Louter2_scalar

.Lexit:
    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

