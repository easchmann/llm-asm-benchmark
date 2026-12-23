# void jacobi2d(long tsteps, long n, double *A, double *B)
# 5-point Jacobi stencil, two half-steps per iteration (B from A, then A from B).
# GNU assembler, AT&T syntax, System V x86-64.

    .text
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    push rbx
    push r12
    push r13

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    add rdi, rdi                    # 2 * tsteps half-steps
    vmovddup ymm15, [rip + .LC0]    # 0.2 in all lanes of ymm15

.half_loop:
    # Row pointers for i = 1:
    #   r10 = source row i, rbx = source row i-1, r12 = source row i+1,
    #   r11 = destination row i.  All advance by 8*n per row.
    mov r10, rdx
    mov rbx, rdx
    mov r12, rdx
    mov r11, rcx
    lea r10, [r10 + rsi*8]          # source     + 8*n  (row 1)
    lea r12, [r12 + rsi*16]         # source     + 16*n (row 2)
    lea r11, [r11 + rsi*8]          # destination + 8*n (row 1)

    # r13 = n-1: exclusive column limit for the scalar loop (j < n-1)
    lea r13, [rsi - 1]
    # rax = 8 * (1 + ((n-2) & ~3)): exclusive byte-offset limit for the
    # vector loop; column j sits at byte offset 8*j inside a row.
    mov rax, rsi
    sub rax, 2
    and rax, -4
    lea rax, [rax + 1]
    shl rax, 3

    mov r8, rsi
    sub r8, 2                       # number of interior rows (n - 2)

.row_loop:
    # ---- vector part: j = 1, 5, 9, ... while 8*j < rax ----
    mov r9, 8
    jmp .vec_check
.vec_loop:
    vmovupd ymm0, [r10 + r9]        # centre
    vmovupd ymm1, [r10 + r9 - 8]    # left   (j-1)
    vaddpd  ymm0, ymm0, ymm1
    vmovupd ymm1, [r10 + r9 + 8]    # right  (j+1)
    vaddpd  ymm0, ymm0, ymm1
    vmovupd ymm1, [r12 + r9]        # below  (i+1, j)
    vaddpd  ymm0, ymm0, ymm1
    vmovupd ymm1, [rbx + r9]        # above  (i-1, j)
    vaddpd  ymm0, ymm0, ymm1
    vmulpd  ymm0, ymm0, ymm15       # * 0.2
    vmovupd [r11 + r9], ymm0
    add r9, 32
.vec_check:
    cmp r9, rax
    jb .vec_loop

    # ---- scalar part: remaining columns, j < n-1 ----
    mov r9, rax
    shr r9, 3                       # first scalar column = 1 + ((n-2) & ~3)
    jmp .scal_check
.scal_loop:
    vmovsd xmm0, [r10 + r9*8]       # centre
    vaddsd xmm0, xmm0, [r10 + r9*8 - 8]   # left
    vaddsd xmm0, xmm0, [r10 + r9*8 + 8]   # right
    vaddsd xmm0, xmm0, [r12 + r9*8]       # below
    vaddsd xmm0, xmm0, [rbx + r9*8]       # above
    vmulsd xmm0, xmm0, xmm15
    vmovsd [r11 + r9*8], xmm0
    inc r9
.scal_check:
    cmp r9, r13
    jb .scal_loop

    # advance all four row pointers by one row (8*n bytes)
    lea r10, [r10 + rsi*8]
    lea r11, [r11 + rsi*8]
    lea rbx, [rbx + rsi*8]
    lea r12, [r12 + rsi*8]
    dec r8
    jnz .row_loop

    # swap source and destination for the next half-step
    xchg rdx, rcx
    dec rdi
    jnz .half_loop

    pop r13
    pop r12
    pop rbx
    vzeroupper
    ret
    .size jacobi2d, . - jacobi2d

    .section .rodata
    .align 8
.LC0:
    .double 0.2
