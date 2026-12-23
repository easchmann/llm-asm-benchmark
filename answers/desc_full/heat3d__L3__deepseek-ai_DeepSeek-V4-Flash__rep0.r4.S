    .text
    .globl heat3d
    .type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

heat3d:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $0x48, %rsp

    # Save arguments
    mov     %rdi, -0x20(%rbp)     # tsteps
    mov     %rsi, -0x28(%rbp)     # n
    mov     %rdx, -0x30(%rbp)     # A
    mov     %rcx, -0x38(%rbp)     # B

    # Constants for AVX2
    vbroadcastsd .LC0(%rip), %ymm14   # 0.125
    vbroadcastsd .LC1(%rip), %ymm15   # -2.0

    # Calculate n*n and n*8, n^2*8
    mov     -0x28(%rbp), %rax
    imul    %rax, %rax
    mov     %rax, -0x18(%rbp)     # n^2

    # Precompute byte offsets: n*8, n^2*8
    mov     -0x28(%rbp), %rax
    shlq    $3, %rax
    mov     %rax, -0x40(%rbp)     # n*8

    mov     -0x18(%rbp), %rax
    shlq    $3, %rax
    mov     %rax, -0x48(%rbp)     # n^2*8

    # Main time step loop
    movq    -0x20(%rbp), %rax
    test    %rax, %rax
    jle     .Ldone

.Ltstep_loop:
    # First phase: A -> B
    movq    $1, -0x8(%rbp)        # i = 1
.Li_loop1:
    movq    -0x8(%rbp), %rax
    mov     -0x28(%rbp), %rcx
    subq    $2, %rcx
    cmpq    %rcx, %rax
    jg      .Ldone_i1

    movq    $1, -0x10(%rbp)       # j = 1
.Lj_loop1:
    movq    -0x10(%rbp), %rax
    mov     -0x28(%rbp), %rcx
    subq    $2, %rcx
    cmpq    %rcx, %rax
    jg      .Ldone_j1

    # Calculate base offset for (i,j,1) in bytes for A and B
    mov     -0x8(%rbp), %rax
    imul    -0x18(%rbp), %rax
    mov     -0x10(%rbp), %rcx
    imul    -0x28(%rbp), %rcx
    add     %rcx, %rax
    addq    $1, %rax              # + k (start at 1)
    shlq    $3, %rax              # * 8 for double

    mov     -0x30(%rbp), %r8      # A base
    mov     -0x38(%rbp), %r9      # B base
    
    # Process k in chunks of 4 using AVX2
    movq    $1, %r10              # k = 1 (byte offset from base)
    mov     -0x28(%rbp), %rbx
    subq    $2, %rbx              # n-2 (last interior k)
    shlq    $3, %rbx              # (n-2)*8 byte offset max

.Lk_loop1:
    cmpq    %rbx, %r10
    jg      .Ldone_k1

    # Check if we can do 4 at once (k+3 <= n-2 in elements, so byte offset ≤ (n-2)*8 - 24)
    movq    %r10, %r11
    addq    $24, %r11
    cmpq    %rbx, %r11
    jg      .Lscalar_k1

    # rsi = byte offset for current k = r10
    movq    %r10, %rsi

    # Load A current
    vmovupd (%r8,%rsi,1), %ymm0

    # Load A[k-1], A[k+1] (neighbors along k)
    movq    %rsi, %r11
    subq    $8, %r11
    vmovupd (%r8,%r11,1), %ymm1
    movq    %rsi, %r11
    addq    $8, %r11
    vmovupd (%r8,%r11,1), %ymm2

    # Load neighbors along j (at k offsets 0-3)
    movq    %rsi, %r11
    subq    -0x40(%rbp), %r11    # -n*8
    vmovupd (%r8,%r11,1), %ymm3
    movq    %rsi, %r11
    addq    -0x40(%rbp), %r11    # +n*8
    vmovupd (%r8,%r11,1), %ymm4

    # Load neighbors along i (at k offsets 0-3)
    movq    %rsi, %r11
    subq    -0x48(%rbp), %r11    # -n^2*8
    vmovupd (%r8,%r11,1), %ymm5
    movq    %rsi, %r11
    addq    -0x48(%rbp), %r11    # +n^2*8
    vmovupd (%r8,%r11,1), %ymm6

    # Compute second differences
    vaddpd %ymm1, %ymm2, %ymm7
    vfmadd231pd %ymm0, %ymm15, %ymm7  # ymm7 = A[k-1] - 2*A[k] + A[k+1]

    vaddpd %ymm3, %ymm4, %ymm8
    vfmadd231pd %ymm0, %ymm15, %ymm8

    vaddpd %ymm5, %ymm6, %ymm9
    vfmadd231pd %ymm0, %ymm15, %ymm9

    # Sum all differences
    vaddpd %ymm7, %ymm8, %ymm10
    vaddpd %ymm9, %ymm10, %ymm10

    # Multiply by 0.125 and add A
    vmulpd  %ymm14, %ymm10, %ymm10
    vaddpd  %ymm0, %ymm10, %ymm10

    # Store to B
    vmovupd %ymm10, (%r9,%rsi,1)

    addq    $32, %r10             # advance k by 4 doubles
    jmp     .Lk_loop1

.Lscalar_k1:
    # Handle remaining k values scalar
    movq    %r10, %rsi

.Lscalar_k1_loop:
    cmpq    %rbx, %r10
    jg      .Ldone_k1

    # Current A value
    movsd   (%r8,%rsi,1), %xmm0

    # A[k-1]
    movsd   -8(%r8,%rsi,1), %xmm1
    # A[k+1]
    movsd   8(%r8,%rsi,1), %xmm2
    # A[j-1]
    movq    %rsi, %r11
    subq    -0x40(%rbp), %r11
    movsd   (%r8,%r11,1), %xmm3
    # A[j+1]
    movq    %rsi, %r11
    addq    -0x40(%rbp), %r11
    movsd   (%r8,%r11,1), %xmm4
    # A[i-1]
    movq    %rsi, %r11
    subq    -0x48(%rbp), %r11
    movsd   (%r8,%r11,1), %xmm5
    # A[i+1]
    movq    %rsi, %r11
    addq    -0x48(%rbp), %r11
    movsd   (%r8,%r11,1), %xmm6

    # Compute second differences
    movsd   %xmm1, %xmm7
    addsd   %xmm2, %xmm7
    movsd   %xmm0, %xmm8
    addsd   %xmm8, %xmm8
    subsd   %xmm8, %xmm7

    movsd   %xmm3, %xmm8
    addsd   %xmm4, %xmm8
    movsd   %xmm0, %xmm9
    addsd   %xmm9, %xmm9
    subsd   %xmm9, %xmm8

    movsd   %xmm5, %xmm9
    addsd   %xmm6, %xmm9
    movsd   %xmm0, %xmm10
    addsd   %xmm10, %xmm10
    subsd   %xmm10, %xmm9

    movsd   %xmm7, %xmm10
    addsd   %xmm8, %xmm10
    addsd   %xmm9, %xmm10

    mulsd   .LC0(%rip), %xmm10
    addsd   %xmm0, %xmm10

    movsd   %xmm10, (%r9,%rsi,1)

    addq    $8, %rsi
    addq    $8, %r10
    jmp     .Lscalar_k1_loop

.Ldone_k1:
    incq    -0x10(%rbp)
    jmp     .Lj_loop1

.Ldone_j1:
    incq    -0x8(%rbp)
    jmp     .Li_loop1

.Ldone_i1:
    # Second phase: B -> A (same structure)
    movq    $1, -0x8(%rbp)
.Li_loop2:
    movq    -0x8(%rbp), %rax
    mov     -0x28(%rbp), %rcx
    subq    $2, %rcx
    cmpq    %rcx, %rax
    jg      .Ldone_i2

    movq    $1, -0x10(%rbp)
.Lj_loop2:
    movq    -0x10(%rbp), %rax
    mov     -0x28(%rbp), %rcx
    subq    $2, %rcx
    cmpq    %rcx, %rax
    jg      .Ldone_j2

    mov     -0x8(%rbp), %rax
    imul    -0x18(%rbp), %rax
    mov     -0x10(%rbp), %rcx
    imul    -0x28(%rbp), %rcx
    add     %rcx, %rax
    addq    $1, %rax
    shlq    $3, %rax

    mov     -0x30(%rbp), %r8      # A
    mov     -0x38(%rbp), %r9      # B

    movq    $1, %r10
    mov     -0x28(%rbp), %rbx
    subq    $2, %rbx
    shlq    $3, %rbx

.Lk_loop2:
    cmpq    %rbx, %r10
    jg      .Ldone_k2

    movq    %r10, %r11
    addq    $24, %r11
    cmpq    %rbx, %r11
    jg      .Lscalar_k2

    movq    %r10, %rsi

    # Load B current
    vmovupd (%r9,%rsi,1), %ymm0

    # B[k-1], B[k+1]
    movq    %rsi, %r11
    subq    $8, %r11
    vmovupd (%r9,%r11,1), %ymm1
    movq    %rsi, %r11
    addq    $8, %r11
    vmovupd (%r9,%r11,1), %ymm2

    # B[j-1], B[j+1]
    movq    %rsi, %r11
    subq    -0x40(%rbp), %r11
    vmovupd (%r9,%r11,1), %ymm3
    movq    %rsi, %r11
    addq    -0x40(%rbp), %r11
    vmovupd (%r9,%r11,1), %ymm4

    # B[i-1], B[i+1]
    movq    %rsi, %r11
    subq    -0x48(%rbp), %r11
    vmovupd (%r9,%r11,1), %ymm5
    movq    %rsi, %r11
    addq    -0x48(%rbp), %r11
    vmovupd (%r9,%r11,1), %ymm6

    # Compute second differences
    vaddpd %ymm1, %ymm2, %ymm7
    vfmadd231pd %ymm0, %ymm15, %ymm7

    vaddpd %ymm3, %ymm4, %ymm8
    vfmadd231pd %ymm0, %ymm15, %ymm8

    vaddpd %ymm5, %ymm6, %ymm9
    vfmadd231pd %ymm0, %ymm15, %ymm9

    vaddpd %ymm7, %ymm8, %ymm10
    vaddpd %ymm9, %ymm10, %ymm10

    vmulpd  %ymm14, %ymm10, %ymm10
    vaddpd  %ymm0, %ymm10, %ymm10

    vmovupd %ymm10, (%r8,%rsi,1)

    addq    $32, %r10
    jmp     .Lk_loop2

.Lscalar_k2:
    movq    %r10, %rsi

.Lscalar_k2_loop:
    cmpq    %rbx, %r10
    jg      .Ldone_k2

    movsd   (%r9,%rsi,1), %xmm0

    movsd   -8(%r9,%rsi,1), %xmm1
    movsd   8(%r9,%rsi,1), %xmm2
    movq    %rsi, %r11
    subq    -0x40(%rbp), %r11
    movsd   (%r9,%r11,1), %xmm3
    movq    %rsi, %r11
    addq    -0x40(%rbp), %r11
    movsd   (%r9,%r11,1), %xmm4
    movq    %rsi, %r11
    subq    -0x48(%rbp), %r11
    movsd   (%r9,%r11,1), %xmm5
    movq    %rsi, %r11
    addq    -0x48(%rbp), %r11
    movsd   (%r9,%r11,1), %xmm6

    movsd   %xmm1, %xmm7
    addsd   %xmm2, %xmm7
    movsd   %xmm0, %xmm8
    addsd   %xmm8, %xmm8
    subsd   %xmm8, %xmm7

    movsd   %xmm3, %xmm8
    addsd   %xmm4, %xmm8
    movsd   %xmm0, %xmm9
    addsd   %xmm9, %xmm9
    subsd   %xmm9, %xmm8

    movsd   %xmm5, %xmm9
    addsd   %xmm6, %xmm9
    movsd   %xmm0, %xmm10
    addsd   %xmm10, %xmm10
    subsd   %xmm10, %xmm9

    movsd   %xmm7, %xmm10
    addsd   %xmm8, %xmm10
    addsd   %xmm9, %xmm10

    mulsd   .LC0(%rip), %xmm10
    addsd   %xmm0, %xmm10

    movsd   %xmm10, (%r8,%rsi,1)

    addq    $8, %rsi
    addq    $8, %r10
    jmp     .Lscalar_k2_loop

.Ldone_k2:
    incq    -0x10(%rbp)
    jmp     .Lj_loop2

.Ldone_j2:
    incq    -0x8(%rbp)
    jmp     .Li_loop2

.Ldone_i2:
    # Decrease tstep counter
    subq    $1, -0x20(%rbp)
    jmp     .Ltstep_loop

.Ldone:
    vzeroupper
    add     $0x48, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .section .rodata
.LC0:
    .double 0.125
.LC1:
    .double -2.0

    .size heat3d, .-heat3d
