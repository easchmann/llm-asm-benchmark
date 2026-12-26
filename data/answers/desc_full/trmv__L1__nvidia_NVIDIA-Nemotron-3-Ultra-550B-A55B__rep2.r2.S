.section .text
.globl trmv
.type trmv, @function
.align 16
trmv:
.cfi_startproc
    # System V AMD64 ABI: rdi=n, rsi=L, rdx=x, rcx=y
    # Callee-saved registers used: rbx, rbp, r12, r13, r14, r15
    # We must preserve them.

    pushq   %rbp
    .cfi_def_cfa_offset 16
    .cfi_offset %rbp, -16
    pushq   %rbx
    .cfi_def_cfa_offset 24
    .cfi_offset %rbx, -24
    pushq   %r12
    .cfi_def_cfa_offset 32
    .cfi_offset %r12, -32
    pushq   %r13
    .cfi_def_cfa_offset 40
    .cfi_offset %r13, -40
    pushq   %r14
    .cfi_def_cfa_offset 48
    .cfi_offset %r14, -48
    pushq   %r15
    .cfi_def_cfa_offset 56
    .cfi_offset %r15, -56

    mov     %rdi, %r12            # r12 = n (callee-saved)
    mov     %rsi, %r13            # r13 = L (callee-saved)
    mov     %rdx, %r14            # r14 = x (callee-saved)
    mov     %rcx, %r15            # r15 = y (callee-saved)

    test    %r12, %r12
    jle     .Lend                 # n >= 1 per spec, but handle 0 safely

    # Precompute row stride in bytes: n * 8
    lea     (,%r12,8), %rbx       # rbx = row_stride_bytes

    # r13 = current row pointer (starts at L)
    # r8  = row index i
    xor     %r8, %r8              # i = 0

.Louter:
    # Vector accumulator (4 partial sums)
    vxorpd  %ymm0, %ymm0, %ymm0
    # Scalar remainder accumulator
    vxorpd  %xmm3, %xmm3, %xmm3

    # Column index j
    xor     %rax, %rax            # j = 0

    # Vectorized loop: process 4 elements per iteration (AVX YMM = 4 doubles)
    # Condition: j + 3 <= i  -->  j <= i - 3
    # We run while rax <= r8 - 3
    lea     -3(%r8), %rdi         # rdi = i - 3 (limit for vector loop start index)
    # If i < 3, rdi becomes negative (large unsigned), cmp will fail immediately.
    # Since rax=0, cmp 0, large_unsigned -> JBE not taken (0 <= large), but we want to skip.
    # Better: check i < 3 explicitly.
    cmp     $3, %r8
    jl      .Lscalar_loop         # if i < 3, skip vector loop

.Lvec_loop:
    # Check if j (rax) <= i-3 (rdi)
    cmp     %rax, %rdi
    jl      .Lscalar_loop         # if rax > rdi (i.e., j > i-3), exit vector loop

    # Load 4 doubles from L[i][j..j+3]
    vmovupd (%r13,%rax,8), %ymm1
    # Load 4 doubles from x[j..j+3]
    vmovupd (%r14,%rax,8), %ymm2
    # Multiply
    vmulpd  %ymm2, %ymm1, %ymm1
    # Accumulate
    vaddpd  %ymm1, %ymm0, %ymm0

    add     $4, %rax              # j += 4
    jmp     .Lvec_loop

.Lscalar_loop:
    # Process remaining j where j <= i
    cmp     %rax, %r8
    jl      .Lhsum                # if j > i, exit scalar loop

    # Load scalar L[i][j] and x[j]
    vmovsd  (%r13,%rax,8), %xmm1
    vmovsd  (%r14,%rax,8), %xmm2
    # Multiply
    vmulsd  %xmm2, %xmm1, %xmm1
    # Accumulate
    vaddsd  %xmm1, %xmm3, %xmm3

    inc     %rax                  # j++
    jmp     .Lscalar_loop

.Lhsum:
    # Horizontal sum of ymm0 (4 doubles: s0, s1, s2, s3)
    # 1. Extract high 128 bits (s2, s3) to xmm1
    vextractf128 $1, %ymm0, %xmm1
    # 2. Add low 128 (s0, s1) and high 128 (s2, s3) -> xmm0 = (s0+s2, s1+s3)
    vaddpd  %xmm1, %xmm0, %xmm0
    # 3. Horizontal add within xmm0 -> xmm0[0] = (s0+s2)+(s1+s3) = total sum
    vhaddpd %xmm0, %xmm0, %xmm0
    # 4. Add scalar remainder
    vaddsd  %xmm3, %xmm0, %xmm0

    # Store result to y[i]
    vmovsd  %xmm0, (%r15,%r8,8)

    # Next row
    inc     %r8                   # i++
    add     %rbx, %r13            # row_ptr += row_stride
    cmp     %r8, %r12
    jl      .Louter

.Lend:
    vzeroupper

    popq    %r15
    .cfi_def_cfa_offset 48
    popq    %r14
    .cfi_def_cfa_offset 40
    popq    %r13
    .cfi_def_cfa_offset 32
    popq    %r12
    .cfi_def_cfa_offset 24
    popq    %rbx
    .cfi_def_cfa_offset 16
    popq    %rbp
    .cfi_def_cfa_offset 8
    ret
.cfi_endproc
.size trmv, .-trmv
