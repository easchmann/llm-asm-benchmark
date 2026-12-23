.section .rodata
.align 32
one_third:
    .double 0.333333333333333314829616256247390992939472198486328125  // 1.0/3.0

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    // Load 1/3 into ymm0 (broadcast to all 4 lanes)
    vbroadcastsd ymm0, one_third(%rip)

    // Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B
    test rdi, rdi
    jle .Lend

.Louter:
    // ---------- Compute B from A (interior points 1 .. n-2) ----------
    // Vectorized loop (4 elements per iteration)
    mov rax, 1                  // i = 1
    mov r8, rsi                 // n
    sub r8, 5                   // n-5 (last i for a full vector: i+3 <= n-2 => i <= n-5)
    cmp rax, r8
    jg .Lscalar_B

.Lvector_B:
    vmovupd ymm1, [rdx + rax*8 - 8]   // A[i-1 .. i+2]
    vmovupd ymm2, [rdx + rax*8]       // A[i   .. i+3]
    vmovupd ymm3, [rdx + rax*8 + 8]   // A[i+1 .. i+4]
    vaddpd  ymm1, ymm1, ymm2
    vaddpd  ymm1, ymm1, ymm3
    vmulpd  ymm1, ymm1, ymm0          // multiply by 1/3
    vmovupd [rcx + rax*8], ymm1       // store to B[i .. i+3]
    add rax, 4
    cmp rax, r8
    jle .Lvector_B

// Scalar remainder for B
.Lscalar_B:
    mov r9, rsi
    sub r9, 2                 // n-2 (last interior index)
    cmp rax, r9
    jg .Ldone_B

.Lscalar_B_loop:
    vmovsd xmm1, [rdx + rax*8 - 8]
    vaddsd xmm1, xmm1, [rdx + rax*8]
    vaddsd xmm1, xmm1, [rdx + rax*8 + 8]
    vmulsd xmm1, xmm1, xmm0   // xmm0 holds 1/3 in low 64 bits
    vmovsd [rcx + rax*8], xmm1
    inc rax
    cmp rax, r9
    jle .Lscalar_B_loop

// ---------- Compute A from B (interior points 1 .. n-2) ----------
.Ldone_B:
    mov rax, 1
    mov r8, rsi
    sub r8, 5
    cmp rax, r8
    jg .Lscalar_A

.Lvector_A:
    vmovupd ymm1, [rcx + rax*8 - 8]   // B[i-1 .. i+2]
    vmovupd ymm2, [rcx + rax*8]       // B[i   .. i+3]
    vmovupd ymm3, [rcx + rax*8 + 8]   // B[i+1 .. i+4]
    vaddpd  ymm1, ymm1, ymm2
    vaddpd  ymm1, ymm1, ymm3
    vmulpd  ymm1, ymm1, ymm0
    vmovupd [rdx + rax*8], ymm1       // store to A[i .. i+3]
    add rax, 4
    cmp rax, r8
    jle .Lvector_A

.Lscalar_A:
    mov r9, rsi
    sub r9, 2
    cmp rax, r9
    jg .Ldone_A

.Lscalar_A_loop:
    vmovsd xmm1, [rcx + rax*8 - 8]
    vaddsd xmm1, xmm1, [rcx + rax*8]
    vaddsd xmm1, xmm1, [rcx + rax*8 + 8]
    vmulsd xmm1, xmm1, xmm0
    vmovsd [rdx + rax*8], xmm1
    inc rax
    cmp rax, r9
    jle .Lscalar_A_loop

.Ldone_A:
    dec rdi
    jnz .Louter

.Lend:
    vzeroupper
    ret

.size jacobi1d, .-jacobi1d
