    .text
    .globl jacobi1d

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rdi, %r12          # tsteps
    mov    %rsi, %r13          # n
    mov    %rdx, %r14          # A base
    mov    %rcx, %r15          # B base

    # Precompute 1/3 in xmm8
    mov    $0x3FD5555555555555, %rax   # double 1/3 in IEEE754
    movq   %rax, %xmm8
    # Broadcast to ymm8
    vbroadcastsd %xmm8, %ymm8

    # Helper: compute vec_count = (n-5)/4 + 1 if n>=5, else 0
    # We'll do it on the fly in each inner loop.

outer_loop:
    test   %r12, %r12
    jz     done

    # ---------- B update: B[i] = (A[i-1]+A[i]+A[i+1])/3 ----------
    mov    %r13, %rax          # n
    sub    $5, %rax            # n-5
    js     scalar_B_all        # if n<5, no vector loop
    shr    $2, %rax            # (n-5)/4
    inc    %rax                # +1 => vec_count
    mov    %rax, %rbx          # rbx = vec_count
    xor    %ecx, %ecx          # j = 0
    lea    1(%rcx,%rcx,4), %rdx  # i_start = 1 + j*4 (but we'll compute incrementally)

    # Use pointer arithmetic:
    # We'll use rdi as index i in [1, n-5]
    mov    $1, %rdi
    lea    -8(%r14), %rsi      # A[i-1] initially = A[0]
    lea    (%r14), %rdx        # A[i] = A[1]
    lea    8(%r14), %rcx       # A[i+1] = A[2]

vector_loop_B:
    test   %rbx, %rbx
    jz     scalar_B_tail

    vmovupd (%rsi), %ymm0      # A[i-1..i+2]
    vmovupd (%rdx), %ymm1      # A[i..i+3]
    vmovupd (%rcx), %ymm2      # A[i+1..i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm8, %ymm0, %ymm0
    vmovupd %ymm0, (%r15,%rdi,8)   # B[i..i+3] where r15+BASE + i*8

    add    $32, %rsi
    add    $32, %rdx
    add    $32, %rcx
    add    $4, %rdi
    dec    %rbx
    jmp    vector_loop_B

scalar_B_tail:
    # rdi now points to next index after vector loop (i = last_vec + 4)
    # We need to process i from rdi to n-2 inclusive
    mov    %r13, %rax
    sub    $2, %rax            # n-2
    cmp    %rdi, %rax
    jl     B_done

scalar_B_loop:
    movsd  -8(%r14,%rdi,8), %xmm0   # A[i-1]
    movsd  (%r14,%rdi,8), %xmm1      # A[i]
    movsd  8(%r14,%rdi,8), %xmm2     # A[i+1]
    addsd  %xmm1, %xmm0
    addsd  %xmm2, %xmm0
    mulsd  %xmm8, %xmm0
    movsd  %xmm0, (%r15,%rdi,8)      # B[i]
    inc    %rdi
    cmp    %rax, %rdi
    jle    scalar_B_loop

B_done:
    jmp    A_update

scalar_B_all:
    # n < 5: process all i=1..n-2 scalar
    mov    $1, %rdi
    mov    %r13, %rax
    sub    $2, %rax
    jmp    scalar_B_loop

# ---------- A update: A[i] = (B[i-1]+B[i]+B[i+1])/3 ----------
A_update:
    mov    %r13, %rax
    sub    $5, %rax
    js     scalar_A_all
    shr    $2, %rax
    inc    %rax
    mov    %rax, %rbx
    mov    $1, %rdi
    lea    -8(%r15), %rsi      # B[i-1]
    lea    (%r15), %rdx        # B[i]
    lea    8(%r15), %rcx       # B[i+1]

vector_loop_A:
    test   %rbx, %rbx
    jz     scalar_A_tail

    vmovupd (%rsi), %ymm0
    vmovupd (%rdx), %ymm1
    vmovupd (%rcx), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm8, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%rdi,8)

    add    $32, %rsi
    add    $32, %rdx
    add    $32, %rcx
    add    $4, %rdi
    dec    %rbx
    jmp    vector_loop_A

scalar_A_tail:
    mov    %r13, %rax
    sub    $2, %rax
    cmp    %rdi, %rax
    jl     A_done

scalar_A_loop:
    movsd  -8(%r15,%rdi,8), %xmm0   # B[i-1]
    movsd  (%r15,%rdi,8), %xmm1      # B[i]
    movsd  8(%r15,%rdi,8), %xmm2     # B[i+1]
    addsd  %xmm1, %xmm0
    addsd  %xmm2, %xmm0
    mulsd  %xmm8, %xmm0
    movsd  %xmm0, (%r14,%rdi,8)
    inc    %rdi
    cmp    %rax, %rdi
    jle    scalar_A_loop

A_done:
    dec    %r12
    jmp    outer_loop

scalar_A_all:
    mov    $1, %rdi
    mov    %r13, %rax
    sub    $2, %rax
    jmp    scalar_A_loop

done:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
