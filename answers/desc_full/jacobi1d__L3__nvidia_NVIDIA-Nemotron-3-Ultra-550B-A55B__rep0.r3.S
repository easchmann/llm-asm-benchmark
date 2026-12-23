.section .rodata
.align 32
one_third_vec:
    .double 0.33333333333333331483  # 1.0/3.0
    .double 0.33333333333333331483
    .double 0.33333333333333331483
    .double 0.33333333333333331483

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
.cfi_startproc
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Validate n >= 3
    cmp     $3, %rsi
    jl      .Ldone

    mov     %rdx, %r8          # A base
    mov     %rcx, %r9          # B base
    mov     %rsi, %r10         # n
    mov     %rdi, %r11         # tsteps counter

    # Load 1/3 constant into ymm0 (caller-saved)
    vmovapd one_third_vec(%rip), %ymm0

    test    %r11, %r11
    jz      .Ldone

.Louter_loop:
    # ---------- Step 1: B from A (src=%r8, dst=%r9) ----------
    mov     %r10, %rdx
    sub     $2, %rdx                 # %rdx = limit = n-2
    mov     %rdx, %rax
    shr     $2, %rax                 # %rax = vector_count = limit/4

    test    %rax, %rax
    jz      .Lscalar1

    xor     %rcx, %rcx               # %rcx = byte offset
.Lvec_loop1:
    vmovupd (%r8,%rcx), %ymm1        # v0 = A[4v .. 4v+3]
    vmovupd 8(%r8,%rcx), %ymm2       # v1 = A[4v+1 .. 4v+4]
    vmovupd 16(%r8,%rcx), %ymm3      # v2 = A[4v+2 .. 4v+5]
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, 8(%r9,%rcx)       # store to B[4v+1 .. 4v+4]
    add     $32, %rcx
    dec     %rax
    jnz     .Lvec_loop1

.Lscalar1:
    mov     %rdx, %rax
    and     $3, %rax                 # %rax = remainder count (0..3)
    test    %rax, %rax
    jz      .Lstep1_done

    mov     %r8, %rsi
    add     %rcx, %rsi               # %rsi = &A[i-1] for first remaining i
    mov     %r9, %rdi
    add     %rcx, %rdi
    add     $8, %rdi                 # %rdi = &B[i] for first remaining i
    mov     %rax, %rcx               # %rcx = remainder count
.Lscalar_loop1:
    vmovsd  (%rsi), %xmm1
    vmovsd  8(%rsi), %xmm2
    vmovsd  16(%rsi), %xmm3
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi)
    add     $8, %rsi
    add     $8, %rdi
    dec     %rcx
    jnz     .Lscalar_loop1

.Lstep1_done:
    # ---------- Step 2: A from B (src=%r9, dst=%r8) ----------
    mov     %r10, %rdx
    sub     $2, %rdx                 # %rdx = limit = n-2
    mov     %rdx, %rax
    shr     $2, %rax                 # %rax = vector_count

    test    %rax, %rax
    jz      .Lscalar2

    xor     %rcx, %rcx
.Lvec_loop2:
    vmovupd (%r9,%rcx), %ymm1
    vmovupd 8(%r9,%rcx), %ymm2
    vmovupd 16(%r9,%rcx), %ymm3
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, 8(%r8,%rcx)
    add     $32, %rcx
    dec     %rax
    jnz     .Lvec_loop2

.Lscalar2:
    mov     %rdx, %rax
    and     $3, %rax
    test    %rax, %rax
    jz      .Lstep2_done

    mov     %r9, %rsi
    add     %rcx, %rsi
    mov     %r8, %rdi
    add     %rcx, %rdi
    add     $8, %rdi
    mov     %rax, %rcx
.Lscalar_loop2:
    vmovsd  (%rsi), %xmm1
    vmovsd  8(%rsi), %xmm2
    vmovsd  16(%rsi), %xmm3
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi)
    add     $8, %rsi
    add     $8, %rdi
    dec     %rcx
    jnz     .Lscalar_loop2

.Lstep2_done:
    dec     %r11
    jnz     .Louter_loop

.Ldone:
    ret
.cfi_endproc
.size jacobi1d, .-jacobi1d
