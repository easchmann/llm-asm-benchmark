    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B

jacobi1d:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp                # align stack

    # We will keep pointers:
    #   r8  = A
    #   r9  = B
    mov     %rdx, %r8               # A
    mov     %rcx, %r9               # B

    # n-2 is the interior count
    lea     -2(%rsi), %rax          # rax = n-2
    mov     %rax, %r10              # r10 = interior elements count

    # Check if interior count == 0? n>=3 so always >=1, but handle anyway
    test    %r10, %r10
    jle     .done

    # Compute vectorized loop parameters
    # We'll process 4 doubles per iteration (AVX2), unrolled to 8 for efficiency
    mov     %r10, %rax              # count
    mov     $8, %rcx
    xor     %edx, %edx
    div     %rcx                    # rax = count / 8, rdx = count % 8

    mov     %rax, %r11              # r11 = full vector iterations
    test    %r11, %r11
    jz      .scalar_remainder

    # Main vector loop using ymm registers (8 doubles)
    .align 16
.Lvector_loop:
    # Step 1: compute B for interior i = 1..n-2 (vectorized)
    # For j from 0 to (full_vector_iter-1)*8 step 8
    # We'll use r12 = current offset in doubles

    mov     $0, %r12                # offset = 0
.Lstep1_vector:
    # Load A[i-1], A[i], A[i+1] for 8 consecutive i (offset in r12)
    vmovupd (%r8,%r12,8), %ymm0     # A[i-1] for 8 points
    vmovupd 8(%r8,%r12,8), %ymm1    # A[i]   for 8 points
    vmovupd 16(%r8,%r12,8), %ymm2   # A[i+1] for 8 points

    vaddpd  %ymm1, %ymm0, %ymm3     # A[i-1]+A[i]
    vaddpd  %ymm2, %ymm3, %ymm3     # +A[i+1]
    vmulpd  .Lone_third(%rip), %ymm3, %ymm3  # /3

    # Store to B[i] (note: B starts at same offset, but i is offset+1)
    mov     %r12, %rax
    add     $1, %rax                # i = offset+1
    vmovupd %ymm3, (%r9,%rax,8)

    add     $8, %r12
    dec     %r11
    jnz     .Lstep1_vector

    # Step 2: compute A from B (vectorized)
    # Reset offset
    mov     $0, %r12
    mov     %r10, %r11
    shr     $3, %r11                # recompute full vector iterations (since count>=8)
.Lstep2_vector:
    vmovupd (%r9,%r12,8), %ymm0     # B[i-1]
    vmovupd 8(%r9,%r12,8), %ymm1    # B[i]
    vmovupd 16(%r9,%r12,8), %ymm2   # B[i+1]

    vaddpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  .Lone_third(%rip), %ymm3, %ymm3

    mov     %r12, %rax
    add     $1, %rax
    vmovupd %ymm3, (%r8,%rax,8)

    add     $8, %r12
    dec     %r11
    jnz     .Lstep2_vector

    # Handle remainder (scalar)
    # rdx = count % 8
    test    %rdx, %rdx
    jz      .check_next_step

    # scalar remainder for step1
    mov     %r10, %rax
    sub     %rdx, %rax              # start index = full_vector*8
    mov     %rax, %r12
.Lrem_step1:
    # scalar compute B_i
    mov     %r12, %rax
    add     $1, %rax                # i = offset+1
    vmovsd  (%r8,%r12,8), %xmm0     # A[i-1]
    vaddsd  8(%r8,%r12,8), %xmm0, %xmm0
    vaddsd  16(%r8,%r12,8), %xmm0, %xmm0
    vdivsd  .Lthree(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rax,8)
    inc     %r12
    cmp     %r10, %r12
    jl      .Lrem_step1

    # scalar remainder for step2
    mov     %r10, %rax
    sub     %rdx, %rax
    mov     %rax, %r12
.Lrem_step2:
    mov     %r12, %rax
    add     $1, %rax
    vmovsd  (%r9,%r12,8), %xmm0
    vaddsd  8(%r9,%r12,8), %xmm0, %xmm0
    vaddsd  16(%r9,%r12,8), %xmm0, %xmm0
    vdivsd  .Lthree(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%rax,8)
    inc     %r12
    cmp     %r10, %r12
    jl      .Lrem_step2

.check_next_step:
    dec     %rdi                    # tsteps--
    jnz     .Lvector_loop           # if more steps, repeat from beginning

.done:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.scalar_remainder:
    # Handle case where interior count < 8 (only scalar possible)
    mov     $0, %r12
.Lscalar_all:
    # Step1 scalar
    mov     %r12, %rax
    add     $1, %rax
    vmovsd  (%r8,%r12,8), %xmm0
    vaddsd  8(%r8,%r12,8), %xmm0, %xmm0
    vaddsd  16(%r8,%r12,8), %xmm0, %xmm0
    vdivsd  .Lthree(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rax,8)

    # Step2 scalar (same index)
    mov     %r12, %rax
    add     $1, %rax
    vmovsd  (%r9,%r12,8), %xmm0
    vaddsd  8(%r9,%r12,8), %xmm0, %xmm0
    vaddsd  16(%r9,%r12,8), %xmm0, %xmm0
    vdivsd  .Lthree(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%rax,8)

    inc     %r12
    cmp     %r10, %r12
    jl      .Lscalar_all

    dec     %rdi
    jnz     .scalar_remainder
    jmp     .done

    .section .rodata
    .align 8
.Lone_third:
    .double 0.33333333333333333333
.Lthree:
    .double 3.0

    .size   jacobi1d, .-jacobi1d
