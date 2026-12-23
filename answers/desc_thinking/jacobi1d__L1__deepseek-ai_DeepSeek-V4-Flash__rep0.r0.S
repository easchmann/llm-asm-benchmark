    .text
    .globl jacobi1d
    .type jacobi1d, @function

# Arguments:
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B

# Registers used:
#   rax, rbx, r8-r15 for loop indices and temps
#   xmm0-xmm15 for vector operations
#   ymm registers for AVX2 (when used)

jacobi1d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    subq    $8, %rsp                  # align stack

    # r12 = tsteps
    # r13 = n
    # r14 = A
    # r15 = B
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15

    # Check if n is small (n < 32) to use scalar path
    cmpq    $32, %r13
    jl      .Lscalar_path

    # Vector path: process 8 doubles at a time with AVX
    .align 16
.Louter_loop:
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i=1..n-2
    movq    $1, %rax                  # i = 1
    movq    %r13, %rbx
    subq    $2, %rbx                  # rbx = n-2 (last valid i)

    .align 16
.Lb_inner:
    # Load A[i-1], A[i], A[i+1]
    leaq    -8(%r14,%rax,8), %r8      # &A[i-1]
    vmovupd (%r8), %ymm0              # A[i-1..i+6]
    vmovupd 8(%r8), %ymm1             # A[i..i+7]
    vmovupd 16(%r8), %ymm2            # A[i+1..i+8]

    # Sum them
    vaddpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3

    # Divide by 3: multiply by (1/3)
    vmulpd  .Lone_third(%rip), %ymm3, %ymm3

    # Store to B[i..i+7]
    vmovupd %ymm3, (%r15,%rax,8)

    addq    $8, %rax
    cmpq    %rbx, %rax
    jl      .Lb_inner

    # Handle remainder (if any)
    cmpq    %rbx, %rax
    jg      .Lb_done
    movq    %rbx, %rax
    subq    $7, %rax                  # process last chunk
    jle     .Lb_done
    # Process last 8 elements (or fewer)
    leaq    -8(%r14,%rax,8), %r8
    vmovupd (%r8), %ymm0
    vmovupd 8(%r8), %ymm1
    vmovupd 16(%r8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  .Lone_third(%rip), %ymm3, %ymm3
    vmovupd %ymm3, (%r15,%rax,8)

.Lb_done:
    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i=1..n-2
    movq    $1, %rax
    movq    %r13, %rbx
    subq    $2, %rbx

    .align 16
.La_inner:
    leaq    -8(%r15,%rax,8), %r8      # &B[i-1]
    vmovupd (%r8), %ymm0
    vmovupd 8(%r8), %ymm1
    vmovupd 16(%r8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  .Lone_third(%rip), %ymm3, %ymm3
    vmovupd %ymm3, (%r14,%rax,8)

    addq    $8, %rax
    cmpq    %rbx, %rax
    jl      .La_inner

    cmpq    %rbx, %rax
    jg      .La_done
    movq    %rbx, %rax
    subq    $7, %rax
    jle     .La_done
    leaq    -8(%r15,%rax,8), %r8
    vmovupd (%r8), %ymm0
    vmovupd 8(%r8), %ymm1
    vmovupd 16(%r8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  .Lone_third(%rip), %ymm3, %ymm3
    vmovupd %ymm3, (%r14,%rax,8)

.La_done:
    decq    %r12
    jnz     .Louter_loop
    jmp     .Lfinish

    # Scalar path for small arrays
    .align 16
.Lscalar_path:
.Lscalar_outer:
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    movq    $1, %rax
.Lscalar_b:
    movsd   -8(%r14,%rax,8), %xmm0
    addsd   (%r14,%rax,8), %xmm0
    addsd   8(%r14,%rax,8), %xmm0
    mulsd   .Lone_third_s(%rip), %xmm0
    movsd   %xmm0, (%r15,%rax,8)
    incq    %rax
    cmpq    %r13, %rax
    js      .Lscalar_b_done
    cmpq    $2, %rax
    jl      .Lscalar_b
    # End scalar B loop (i goes 1..n-2)
    decq    %rax
    cmpq    %r13, %rax
    jge     .Lscalar_b_done
    jmp     .Lscalar_b_check
.Lscalar_b_check:
    movq    $1, %rax
    cmpq    %r13, %rax
    jge     .Lscalar_b_done
    cmpq    $1, %rax
    jle     .Lscalar_b_cont
.Lscalar_b_cont:
    movq    $1, %rax
.Lscalar_b_loop:
    movsd   -8(%r14,%rax,8), %xmm0
    addsd   (%r14,%rax,8), %xmm0
    addsd   8(%r14,%rax,8), %xmm0
    mulsd   .Lone_third_s(%rip), %xmm0
    movsd   %xmm0, (%r15,%rax,8)
    incq    %rax
    cmpq    %r13, %rax
    jge     .Lscalar_b_done
    cmpq    $1, %rax
    jg      .Lscalar_b_loop
.Lscalar_b_done:

    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    movq    $1, %rax
.Lscalar_a_loop:
    movsd   -8(%r15,%rax,8), %xmm0
    addsd   (%r15,%rax,8), %xmm0
    addsd   8(%r15,%rax,8), %xmm0
    mulsd   .Lone_third_s(%rip), %xmm0
    movsd   %xmm0, (%r14,%rax,8)
    incq    %rax
    cmpq    %r13, %rax
    jge     .Lscalar_a_done
    cmpq    $1, %rax
    jg      .Lscalar_a_loop
.Lscalar_a_done:

    decq    %r12
    jnz     .Lscalar_outer

.Lfinish:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
    .align 32
.Lone_third:
    .double 0.33333333333333333333
    .double 0.33333333333333333333
    .double 0.33333333333333333333
    .double 0.33333333333333333333
    .double 0.33333333333333333333
    .double 0.33333333333333333333
    .double 0.33333333333333333333
    .double 0.33333333333333333333
.Lone_third_s:
    .double 0.33333333333333333333

    .size jacobi1d, .-jacobi1d
