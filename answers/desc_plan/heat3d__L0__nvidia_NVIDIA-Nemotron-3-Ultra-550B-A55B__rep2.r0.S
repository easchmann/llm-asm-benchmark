.section .rodata
.align 32
c_0_125:
    .double 0.125

.section .text
.globl heat3d
.align 16

.macro PASS src_base dest_base
    mov r11, \dest_base
    sub r11, \src_base          # r11 = dest - src (constant for this pass)

    mov r8, r13
    sub r8, 2                   # r8 = n-2 (limit for i and j loops)

    mov rbp, 1                  # i = 1
.i_loop\@:
    cmp rbp, r8
    jg .i_loop_end\@

    mov r9, 1                   # j = 1
.j_loop\@:
    cmp r9, r8
    jg .j_loop_end\@

    # base_src = src_base + i*rbx + j*n*8
    mov rax, rbp
    imul rax, rbx               # i * n^2 * 8
    lea rcx, [r9 * 8]
    imul rcx, r13               # j * n * 8
    add rax, rcx
    add rax, \src_base          # rax = base_src

    # Neighbor plane base pointers
    mov rcx, rax
    sub rcx, rbx                # rcx = base_src_im1
    mov rdx, rax
    add rdx, rbx                # rdx = base_src_ip1
    mov rsi, rax
    lea rsi, [rsi + r13*8]      # rsi = base_src_jp1
    mov rdi, rax
    lea rdi, [rdi - r13*8]      # rdi = base_src_jm1

    # k loop
    mov r10, 1                  # k = 1
    mov r8, r13
    sub r8, 5                   # r8 = n-5 (vector loop limit)
    cmp r10, r8
    jg .vector_end\@

.vector_loop\@:
    # Load center plane vectors (src)
    vmovupd ymm0, [rax + r10*8]           # center: k, k+1, k+2, k+3
    vmovupd ymm1, [rax + r10*8 + 8]       # kp1:   k+1, k+2, k+3, k+4
    vmovupd ymm2, [rax + r10*8 - 8]       # km1:   k-1, k, k+1, k+2

    # Load neighbor planes (only center needed)
    vmovupd ymm3, [rdx + r10*8]           # ip1 center
    vmovupd ymm4, [rcx + r10*8]           # im1 center
    vmovupd ymm5, [rsi + r10*8]           # jp1 center
    vmovupd ymm6, [rdi + r10*8]           # jm1 center

    # i-direction: 0.125 * (ip1 - 2*center + im1)
    vsubpd ymm7, ymm3, ymm0
    vsubpd ymm7, ymm7, ymm0
    vaddpd ymm7, ymm7, ymm4
    vmulpd ymm7, ymm7, ymm14

    # j-direction: 0.125 * (jp1 - 2*center + jm1)
    vsubpd ymm8, ymm5, ymm0
    vsubpd ymm8, ymm8, ymm0
    vaddpd ymm8, ymm8, ymm6
    vmulpd ymm8, ymm8, ymm14

    # k-direction: 0.125 * (kp1 - 2*center + km1)
    vsubpd ymm9, ymm1, ymm0
    vsubpd ymm9, ymm9, ymm0
    vaddpd ymm9, ymm9, ymm2
    vmulpd ymm9, ymm9, ymm14

    # Sum: term_i + term_j + term_k + center
    vaddpd ymm10, ymm7, ymm8
    vaddpd ymm10, ymm10, ymm9
    vaddpd ymm10, ymm10, ymm0

    # Store to dest (dest = src + diff = rax + r11)
    vmovupd [rax + r11 + r10*8], ymm10

    add r10, 4
    cmp r10, r8
    jle .vector_loop\@

.vector_end\@:
    # Restore r8 = n-2 for scalar loop
    mov r8, r13
    sub r8, 2
    cmp r10, r8
    jg .j_loop_end\@

.scalar_loop\@:
    # Load scalars
    movsd xmm0, [rax + r10*8]           # center
    movsd xmm1, [rax + r10*8 + 8]       # kp1
    movsd xmm2, [rax + r10*8 - 8]       # km1
    movsd xmm3, [rdx + r10*8]           # ip1
    movsd xmm4, [rcx + r10*8]           # im1
    movsd xmm5, [rsi + r10*8]           # jp1
    movsd xmm6, [rdi + r10*8]           # jm1

    # i-dir
    movsd xmm7, xmm3
    subsd xmm7, xmm0
    subsd xmm7, xmm0
    addsd xmm7, xmm4
    mulsd xmm7, xmm14

    # j-dir
    movsd xmm8, xmm5
    subsd xmm8, xmm0
    subsd xmm8, xmm0
    addsd xmm8, xmm6
    mulsd xmm8, xmm14

    # k-dir
    movsd xmm9, xmm1
    subsd xmm9, xmm0
    subsd xmm9, xmm0
    addsd xmm9, xmm2
    mulsd xmm9, xmm14

    # sum
    addsd xmm7, xmm8
    addsd xmm7, xmm9
    addsd xmm7, xmm0

    # store
    movsd [rax + r11 + r10*8], xmm7

    inc r10
    cmp r10, r8
    jle .scalar_loop\@

.j_loop_end\@:
    inc r9
    jmp .j_loop\@

.i_loop_end\@:
.endm

heat3d:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 16

    # Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
    mov r12, rdi        # tsteps
    mov r13, rsi        # n
    mov r14, rdx        # A (fixed)
    mov r15, rcx        # B (fixed)

    # rbx = n * n * 8
    mov rax, r13
    imul rax, r13
    shl rax, 3
    mov rbx, rax

    # Broadcast 0.125
    vbroadcastsd ymm14, [c_0_125]
    movsd        xmm14, [c_0_125]

.tstep_loop:
    # Pass 1: A -> B
    PASS r14, r15
    # Pass 2: B -> A
    PASS r15, r14

    dec r12
    jnz .tstep_loop

    add rsp, 16
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
