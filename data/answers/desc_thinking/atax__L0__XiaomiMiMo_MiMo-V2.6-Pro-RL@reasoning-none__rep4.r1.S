.text
.globl atax
.type atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# rdi: m
# rsi: n
# rdx: A
# rcx: x
# r8:  y
# r9:  tmp

atax:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp

    mov %rdi, %r13         # r13 = m
    mov %rsi, %r14         # r14 = n
    mov %rdx, %r15         # r15 = A base
    mov %rcx, %rbx         # rbx = x base
    mov %r8,  %r12         # r12 = y base
    mov %r9,  %rbp         # rbp = tmp

    # Zero y[0..n-1]
    mov %r12, %rdi
    xor %eax, %eax
    mov %r14, %rcx
    cld
    rep stosq

    # Main loop: i = 0 .. m-1
    xor %r8, %r8           # r8 = i

.atax_row_loop:
    cmp %r13, %r8
    jge .atax_done

    # Compute A_row offset: i*n*8
    mov %r8, %rax
    imul %r14, %rax        # i*n
    lea (%r15, %rax, 8), %rdi   # rdi = &A[i*n]

    # ----- Inner Loop 1: tmp[i] = sum(A[i][:] * x[:]) -----
    vxorpd %xmm0, %xmm0, %xmm0    # acc for vector part
    vxorpd %xmm4, %xmm4, %xmm4    # acc for scalar tail

    # Check if n >= 4 for vector processing
    cmp $4, %r14
    jl .atax_dot_scalar

    # Vector loop: process 4 doubles at a time
    mov %r14, %rcx
    xor %rax, %rax

.atax_dot_vec_loop:
    cmp $4, %rcx
    jl .atax_dot_vec_exit

    vmovupd (%rbx, %rax), %ymm10
    vmovupd (%rdi, %rax), %ymm11
    vmulpd %ymm11, %ymm10, %ymm12
    vaddpd %ymm12, %ymm0, %ymm0

    add $32, %rax
    sub $4, %rcx
    jmp .atax_dot_vec_loop

.atax_dot_vec_exit:
    # Scalar tail
    cmp $0, %rcx
    je .atax_dot_reduce

.atax_dot_tail:
    movsd (%rbx, %rax), %xmm10
    movsd (%rdi, %rax), %xmm11
    mulsd %xmm10, %xmm11
    addsd %xmm11, %xmm4
    add $8, %rax
    dec %rcx
    jnz .atax_dot_tail
    jmp .atax_dot_reduce

.atax_dot_scalar:
    # n < 4: all scalar
    mov %r14, %rcx
    cmp $0, %rcx
    je .atax_dot_reduce
    xor %rax, %rax

.atax_dot_scalar_loop:
    movsd (%rbx, %rax), %xmm10
    movsd (%rdi, %rax), %xmm11
    mulsd %xmm10, %xmm11
    addsd %xmm11, %xmm4
    add $8, %rax
    dec %rcx
    jnz .atax_dot_scalar_loop

.atax_dot_reduce:
    # Reduce ymm0 (vector accumulator) to scalar
    vextractf128 $1, %ymm0, %xmm1    # xmm1 = high 128 of ymm0
    vaddpd %xmm1, %xmm0, %xmm0       # xmm0 = sum of both 128-bit halves
    vunpckhpd %xmm1, %xmm0, %xmm2    # hmm, simplify:
    # Actually: add lanes
    vpermilpd $1, %xmm0, %xmm1       # swap lanes
    vaddsd %xmm1, %xmm0, %xmm0       # add both lanes
    vaddsd %xmm4, %xmm0, %xmm0       # add scalar acc

    # Store tmp[i]
    movsd %xmm0, (%rbp, %r8, 8)

    # ----- Inner Loop 2: y[:] += A[i][:] * tmp[i] -----
    vbroadcastsd (%rbp, %r8, 8), %ymm0   # ymm0 = tmp[i] replicated

    mov %r14, %rcx
    xor %rax, %rax

    # Check vector
    cmp $4, %r14
    jl .atax_axpy_scalar

.atax_axpy_vec_loop:
    cmp $4, %rcx
    jl .atax_axpy_vec_exit

    vmovupd (%rdi, %rax), %ymm10
    vmulpd %ymm0, %ymm10, %ymm11
    vaddpd (%r12, %rax), %ymm11, %ymm11
    vmovupd %ymm11, (%r12, %rax)

    add $32, %rax
    sub $4, %rcx
    jmp .atax_axpy_vec_loop

.atax_axpy_vec_exit:
    cmp $0, %rcx
    je .atax_row_end

.atax_axpy_tail:
    movsd (%rdi, %rax), %xmm10
    mulsd %xmm0, %xmm10
    addsd (%r12, %rax), %xmm10
    movsd %xmm10, (%r12, %rax)
    add $8, %rax
    dec %rcx
    jnz .atax_axpy_tail
    jmp .atax_row_end

.atax_axpy_scalar:
    # n < 4: all scalar for axpy
    mov %r14, %rcx
    cmp $0, %rcx
    je .atax_row_end
    xor %rax, %rax

.atax_axpy_scalar_loop:
    movsd (%rdi, %rax), %xmm10
    mulsd %xmm0, %xmm10
    addsd (%r12, %rax), %xmm10
    movsd %xmm10, (%r12, %rax)
    add $8, %rax
    dec %rcx
    jnz .atax_axpy_scalar_loop

.atax_row_end:
    inc %r8               # i++
    jmp .atax_row_loop

.atax_done:
    vzeroupper
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size atax, .-atax
