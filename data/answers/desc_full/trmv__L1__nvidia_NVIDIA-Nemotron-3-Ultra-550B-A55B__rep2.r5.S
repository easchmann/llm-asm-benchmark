.section .text
.globl trmv
.type trmv, @function
.align 16
trmv:
.cfi_startproc
    # System V AMD64 ABI: rdi=n, rsi=L, rdx=x, rcx=y
    # Callee-saved registers: rbx, rbp, r12-r15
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

    mov     %rdi, %r12            # r12 = n
    mov     %rsi, %r13            # r13 = L (row-major)
    mov     %rdx, %r14            # r14 = x
    mov     %rcx, %r15            # r15 = y

    test    %r12, %r12
    jle     .Lend                 # n >= 1 per spec, but handle 0 safely

    # Precompute row stride in bytes: n * 8
    lea     (,%r12,8), %rbx       # rbx = row_stride

    xor     %r8, %r8              # r8 = i (row index)
    mov     %r13, %r10            # r10 = pointer to start of current row (L + i*n*8)

.Lrow_loop:
    cmp     %r8, %r12
    jge     .Lend

    # Vector accumulator for 4 partial sums
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %r9, %r9              # r9 = j (column index)

.Lvec_loop:
    # Check if at least 4 elements remain in this row (j+3 <= i)
    lea     3(%r9), %rdi
    cmp     %rdi, %r8
    jl      .Lhoriz_sum           # not enough for a full vector

    # Load 4 elements from L[i][j..j+3] and x[j..j+3]
    vmovupd (%r10,%r9,8), %ymm1
    vmovupd (%r14,%r9,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    add     $4, %r9
    jmp     .Lvec_loop

.Lhoriz_sum:
    # Horizontal sum of ymm0 -> xmm0 (low 64 bits)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   # xmm0[63:0] = sum of 4 elements

    # Scalar remainder loop (0..3 elements)
.Lscalar_loop:
    cmp     %r9, %r8
    jl      .Lstore               # j > i, done

    vmovsd  (%r10,%r9,8), %xmm1
    vmovsd  (%r14,%r9,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %r9
    jmp     .Lscalar_loop

.Lstore:
    vmovsd  %xmm0, (%r15,%r8,8)   # y[i] = sum

    # Advance to next row
    inc     %r8
    add     %rbx, %r10            # row_start += n*8
    jmp     .Lrow_loop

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
