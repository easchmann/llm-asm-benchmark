    .text
    .globl trmm

trmm:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Save arguments
    movq    %rdi, %r12          # m
    movq    %rsi, %rbp          # n
    movq    %rdx, %rbx          # A
    movq    %rcx, %r14          # B

    # Save alpha in xmm6 (callee-saved in SysV)
    vmovapd %xmm0, %xmm6

    # If m==1, scale row 0 by alpha and return
    cmpq    $1, %r12
    jne     .Lm_gt_1

    # Scale row 0: for j=0..n-1: B[0][j] *= alpha
    xorq    %r9, %r9            # j
.Lscale_m1:
    cmpq    %rbp, %r9
    jge     .Ldone
    movsd   (%r14,%r9,8), %xmm0
    mulsd   %xmm6, %xmm0
    movsd   %xmm0, (%r14,%r9,8)
    incq    %r9
    jmp     .Lscale_m1

.Lm_gt_1:
    # Choose vector path
    cmpq    $4, %rbp
    jge     .Luse_avx
    cmpq    $2, %rbp
    jge     .Luse_sse
    jmp     .Luse_scalar

# ----------------------------------------------------------------------
# AVX path (n >= 4)
# ----------------------------------------------------------------------
.Luse_avx:
    xorq    %r9, %r9            # i = 0
.Lavx_i_loop:
    # r13 = B_row_i = B + i*n*8
    movq    %r9, %rax
    imulq   %rbp, %rax
    shlq    $3, %rax
    addq    %r14, %rax
    movq    %rax, %r13

    # k = i+1
    leaq    1(%r9), %r10
.Lavx_k_loop:
    cmpq    %r12, %r10
    jge     .Lavx_after_k

    # a_val = A[k*m + i] - broadcast from memory directly
    movq    %r10, %rax
    imulq   %r12, %rax
    addq    %r9, %rax
    shlq    $3, %rax
    addq    %rbx, %rax
    vbroadcastsd (%rax), %ymm2

    # rax = B_row_k = B + k*n*8
    movq    %r10, %rax
    imulq   %rbp, %rax
    shlq    $3, %rax
    addq    %r14, %rax

    # Inner j loop: 4 doubles at a time
    xorq    %r11, %r11          # j
    movq    %rbp, %rcx
    shrq    $2, %rcx            # vec_count
.Lavx_j_loop:
    vmovupd (%r13,%r11,8), %ymm0
    vmovupd (%rax,%r11,8), %ymm1
    vfmadd231pd %ymm2, %ymm1, %ymm0
    vmovupd %ymm0, (%r13,%r11,8)
    addq    $4, %r11
    decq    %rcx
    jnz     .Lavx_j_loop

    # Remainder (scalar)
.Lavx_rem:
    cmpq    %rbp, %r11
    jge     .Lavx_next_k
    movsd   (%r13,%r11,8), %xmm0
    movsd   (%rax,%r11,8), %xmm1
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r13,%r11,8)
    incq    %r11
    jmp     .Lavx_rem

.Lavx_next_k:
    incq    %r10
    jmp     .Lavx_k_loop

.Lavx_after_k:
    # Scale row i by alpha - broadcast from xmm6 (callee-saved)
    vmovapd %xmm6, %xmm0
    vbroadcastsd %xmm0, %ymm1
    xorq    %r11, %r11
    movq    %rbp, %rcx
    shrq    $2, %rcx
.Lavx_scale_vec:
    vmovupd (%r13,%r11,8), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%r11,8)
    addq    $4, %r11
    decq    %rcx
    jnz     .Lavx_scale_vec
.Lavx_scale_rem:
    cmpq    %rbp, %r11
    jge     .Lavx_next_i
    movsd   (%r13,%r11,8), %xmm0
    mulsd   %xmm6, %xmm0
    movsd   %xmm0, (%r13,%r11,8)
    incq    %r11
    jmp     .Lavx_scale_rem

.Lavx_next_i:
    incq    %r9
    cmpq    %r12, %r9
    jl      .Lavx_i_loop
    jmp     .Ldone

# ----------------------------------------------------------------------
# SSE path (n == 2 or 3)
# ----------------------------------------------------------------------
.Luse_sse:
    xorq    %r9, %r9            # i
.Lsse_i_loop:
    movq    %r9, %rax
    imulq   %rbp, %rax
    shlq    $3, %rax
    addq    %r14, %rax
    movq    %rax, %r13          # B_row_i

    leaq    1(%r9), %r10        # k = i+1
.Lsse_k_loop:
    cmpq    %r12, %r10
    jge     .Lsse_after_k

    # a_val = A[k*m + i] - broadcast from memory
    movq    %r10, %rax
    imulq   %r12, %rax
    addq    %r9, %rax
    shlq    $3, %rax
    addq    %rbx, %rax
    vbroadcastsd (%rax), %xmm2

    # B_row_k = B + k*n*8
    movq    %r10, %rax
    imulq   %rbp, %rax
    shlq    $3, %rax
    addq    %r14, %rax

    xorq    %r11, %r11          # j
    # Process in 2 doubles at a time if n>=2
    movq    %rbp, %rcx
    shrq    $1, %rcx
.Lsse_j_vec:
    movupd  (%r13,%r11,8), %xmm0
    movupd  (%rax,%r11,8), %xmm1
    mulpd   %xmm2, %xmm1
    addpd   %xmm1, %xmm0
    movupd  %xmm0, (%r13,%r11,8)
    addq    $2, %r11
    decq    %rcx
    jnz     .Lsse_j_vec

    # Remainder (could be 0 or 1)
.Lsse_rem:
    cmpq    %rbp, %r11
    jge     .Lsse_next_k
    movsd   (%r13,%r11,8), %xmm0
    movsd   (%rax,%r11,8), %xmm1
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r13,%r11,8)
    incq    %r11
    jmp     .Lsse_rem

.Lsse_next_k:
    incq    %r10
    jmp     .Lsse_k_loop

.Lsse_after_k:
    # Scale row i - broadcast from xmm6
    vmovapd %xmm6, %xmm0
    vbroadcastsd %xmm0, %xmm1
    xorq    %r11, %r11
    movq    %rbp, %rcx
    shrq    $1, %rcx
.Lsse_scale_vec:
    movupd  (%r13,%r11,8), %xmm0
    mulpd   %xmm1, %xmm0
    movupd  %xmm0, (%r13,%r11,8)
    addq    $2, %r11
    decq    %rcx
    jnz     .Lsse_scale_vec
.Lsse_scale_rem:
    cmpq    %rbp, %r11
    jge     .Lsse_next_i
    movsd   (%r13,%r11,8), %xmm0
    mulsd   %xmm6, %xmm0
    movsd   %xmm0, (%r13,%r11,8)
    incq    %r11
    jmp     .Lsse_scale_rem

.Lsse_next_i:
    incq    %r9
    cmpq    %r12, %r9
    jl      .Lsse_i_loop
    jmp     .Ldone

# ----------------------------------------------------------------------
# Scalar path (n == 1)
# ----------------------------------------------------------------------
.Luse_scalar:
    xorq    %r9, %r9            # i
.Lscalar_i_loop:
    movq    %r9, %rax
    imulq   %rbp, %rax
    shlq    $3, %rax
    addq    %r14, %rax
    movq    %rax, %r13          # B_row_i

    leaq    1(%r9), %r10        # k = i+1
.Lscalar_k_loop:
    cmpq    %r12, %r10
    jge     .Lscalar_after_k

    # a_val = A[k*m + i]
    movq    %r10, %rax
    imulq   %r12, %rax
    addq    %r9, %rax
    shlq    $3, %rax
    addq    %rbx, %rax
    movsd   (%rax), %xmm1       # a_val

    # B_row_k = B + k*n*8
    movq    %r10, %rax
    imulq   %rbp, %rax
    shlq    $3, %rax
    addq    %r14, %rax

    xorq    %r11, %r11          # j (n can only be 1 here)
.Lscalar_j_loop:
    cmpq    %rbp, %r11
    jge     .Lscalar_next_k
    movsd   (%r13,%r11,8), %xmm0
    movsd   (%rax,%r11,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, (%r13,%r11,8)
    incq    %r11
    jmp     .Lscalar_j_loop

.Lscalar_next_k:
    incq    %r10
    jmp     .Lscalar_k_loop

.Lscalar_after_k:
    # Scale row i by alpha
    xorq    %r11, %r11
.Lscalar_scale:
    cmpq    %rbp, %r11
    jge     .Lscalar_next_i
    movsd   (%r13,%r11,8), %xmm0
    mulsd   %xmm6, %xmm0
    movsd   %xmm0, (%r13,%r11,8)
    incq    %r11
    jmp     .Lscalar_scale

.Lscalar_next_i:
    incq    %r9
    cmpq    %r12, %r9
    jl      .Lscalar_i_loop
    jmp     .Ldone

.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
