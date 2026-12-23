.section .rodata
.align 32
one_third:
    .double 0.33333333333333331483   # 1.0/3.0

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    mov     r10, rdi            # tsteps counter
    mov     r11, rsi            # n
    lea     r11, [r11 - 2]      # r11 = n-2 (number of updated elements)
    vbroadcastsd ymm4, [rel one_third]   # ymm4 = 1/3 in all lanes

.Ltsteps_loop:
    # ---- First inner loop: B[i] = (A[i-1]+A[i]+A[i+1])/3 for i=1..n-2 ----
    # Vectorized part (4 doubles per iteration)
    xor     r9, r9              # byte offset j*8, j = i-1 from 0 to count-1
    mov     rax, r11
    and     rax, -4             # round down to multiple of 4
    shl     rax, 3              # rax = vec_count_bytes
    test    rax, rax
    jz      .Lvec_done_B

.Lvec_loop_B:
    vmovupd ymm0, [rdx + r9]        # A[j]
    vmovupd ymm1, [rdx + r9 + 8]    # A[j+1]
    vmovupd ymm2, [rdx + r9 + 16]   # A[j+2]
    vaddpd  ymm0, ymm0, ymm1
    vaddpd  ymm0, ymm0, ymm2
    vmulpd  ymm0, ymm0, ymm4
    vmovupd [rcx + r9 + 8], ymm0    # B[j+1] (i = j+1)
    add     r9, 32
    cmp     r9, rax
    jne     .Lvec_loop_B

.Lvec_done_B:
    # Remainder (0..3 elements)
    mov     r8, r11
    and     r8, 3
    test    r8, r8
    jz      .Lrem_done_B
    lea     rsi, [rdx + r9]       # A + j
    lea     rdi, [rcx + r9 + 8]   # B + i (i = j+1)

.Lrem_loop_B:
    vmovsd  xmm0, [rsi]           # A[i-1]
    vaddsd  xmm0, xmm0, [rsi+8]   # + A[i]
    vaddsd  xmm0, xmm0, [rsi+16]  # + A[i+1]
    vmulsd  xmm0, xmm0, xmm4      # * 1/3
    vmovsd  [rdi], xmm0
    add     rsi, 8
    add     rdi, 8
    dec     r8
    jne     .Lrem_loop_B

.Lrem_done_B:
    # ---- Second inner loop: A[i] = (B[i-1]+B[i]+B[i+1])/3 for i=1..n-2 ----
    xor     r9, r9
    mov     rax, r11
    and     rax, -4
    shl     rax, 3
    test    rax, rax
    jz      .Lvec_done_A

.Lvec_loop_A:
    vmovupd ymm0, [rcx + r9]        # B[j]
    vmovupd ymm1, [rcx + r9 + 8]    # B[j+1]
    vmovupd ymm2, [rcx + r9 + 16]   # B[j+2]
    vaddpd  ymm0, ymm0, ymm1
    vaddpd  ymm0, ymm0, ymm2
    vmulpd  ymm0, ymm0, ymm4
    vmovupd [rdx + r9 + 8], ymm0    # A[j+1]
    add     r9, 32
    cmp     r9, rax
    jne     .Lvec_loop_A

.Lvec_done_A:
    mov     r8, r11
    and     r8, 3
    test    r8, r8
    jz      .Lrem_done_A
    lea     rsi, [rcx + r9]       # B + j
    lea     rdi, [rdx + r9 + 8]   # A + i

.Lrem_loop_A:
    vmovsd  xmm0, [rsi]
    vaddsd  xmm0, xmm0, [rsi+8]
    vaddsd  xmm0, xmm0, [rsi+16]
    vmulsd  xmm0, xmm0, xmm4
    vmovsd  [rdi], xmm0
    add     rsi, 8
    add     rdi, 8
    dec     r8
    jne     .Lrem_loop_A

.Lrem_done_A:
    dec     r10
    jne     .Ltsteps_loop

    vzeroupper
    ret

.size jacobi1d, .-jacobi1d
