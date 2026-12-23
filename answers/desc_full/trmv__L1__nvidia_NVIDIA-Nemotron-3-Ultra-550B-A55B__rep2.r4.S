.section .text
.globl trmv
.type trmv, @function
.align 16
trmv:
.cfi_startproc
    # System V AMD64 ABI: rdi=n, rsi=L, rdx=x, rcx=y
    # Callee-saved registers used: rbx, rbp, r12, r13, r14, r15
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
    mov     %rsi, %r13            # r13 = L (column-major)
    mov     %rdx, %r14            # r14 = x
    mov     %rcx, %r15            # r15 = y

    test    %r12, %r12
    jle     .Lend                 # n >= 1 per spec, but handle 0 safely

    # Precompute strides in bytes
    lea     (,%r12,8), %rbx       # rbx = n * 8 (column stride)
    lea     8(%rbx), %r11         # r11 = (n+1) * 8 (increment for column start)

    # Zero y (vectorized)
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %r8, %r8              # r8 = 0
.Lzero_vec:
    cmp     %r8, %r12
    jge     .Lzero_rem
    vmovupd %ymm0, (%r15,%r8,8)
    add     $4, %r8
    jmp     .Lzero_vec
.Lzero_rem:
    cmp     %r8, %r12
    jge     .Lzero_done
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%r8,8)
    inc     %r8
    jmp     .Lzero_rem
.Lzero_done:

    # Column-oriented algorithm: y += x[j] * L[:,j] for rows i=j..n-1
    # L is column-major lower triangular: column j has valid entries at rows j..n-1
    # These entries are contiguous in memory starting at L + j*(n+1)*8
    xor     %r8, %r8              # j = 0
    mov     %r13, %r9             # r9 = pointer to start of current column's valid part (L + j*(n+1)*8)
    mov     %r15, %r10            # r10 = pointer to y[j] (y + j*8)

.Lcol_loop:
    cmp     %r8, %r12
    jge     .Lcol_done

    # Load x[j] and broadcast to ymm1
    vmovsd  (%r14,%r8,8), %xmm0
    vbroadcastsd %xmm0, %ymm1

    # Number of elements in this column: n - j
    mov     %r12, %rcx
    sub     %r8, %rcx             # rcx = n - j

    # Vector loop: process 4 elements at a time
    xor     %rax, %rax            # offset within column
    cmp     $4, %rcx
    jl      .Lscalar_col

.Lvec_col:
    # Check if at least 4 elements remain: rax <= rcx - 4
    lea     -4(%rcx), %rdi
    cmp     %rax, %rdi
    jl      .Lscalar_col

    # Load 4 contiguous elements from column j (rows i = j+rax .. j+rax+3)
    vmovupd (%r9,%rax,8), %ymm2
    # Multiply by x[j]
    vmulpd  %ymm1, %ymm2, %ymm2
    # Load corresponding y elements
    vmovupd (%r10,%rax,8), %ymm3
    # Accumulate
    vaddpd  %ymm2, %ymm3, %ymm3
    # Store back
    vmovupd %ymm3, (%r10,%rax,8)

    add     $4, %rax
    jmp     .Lvec_col

.Lscalar_col:
    # Process remaining 0..3 elements
    cmp     %rax, %rcx
    jle     .Lcol_next

    vmovsd  (%r9,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  (%r10,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r10,%rax,8)

    inc     %rax
    jmp     .Lscalar_col

.Lcol_next:
    # Advance to next column
    inc     %r8                   # j++
    add     %r11, %r9             # column start += (n+1)*8
    add     $8, %r10              # y start += 8 (move to next row)
    jmp     .Lcol_loop

.Lcol_done:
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
