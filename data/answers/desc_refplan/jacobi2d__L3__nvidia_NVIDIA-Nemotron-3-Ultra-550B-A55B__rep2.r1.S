.text
.globl jacobi2d
.type jacobi2d, @function

jacobi2d:
    push    %rbx                # callee-saved
    push    %r12                # callee-saved
    push    %r13                # callee-saved (holds vector limit)

    vbroadcastsd    const_0_2(%rip), %ymm15   # 0.2 in all lanes

    shl     $1, %rdi            # half-steps = 2 * tsteps

    # compute vector loop limit: 1 + ((n-2) & -4)
    mov     %rsi, %r13
    sub     $2, %r13
    and     $-4, %r13
    add     $1, %r13

half_step_loop:
    # initialize row pointers for first interior row (i = 1)
    lea     (%rdx,%rsi,8), %r10     # src row 1
    mov     %rdx, %rbx              # src row 0
    lea     (%rdx,%rsi,8), %r12     # src row 2: first lea gives row 1
    lea     (%r12,%rsi,8), %r12     # second lea gives row 2 (rdx + 2*rsi*8)
    lea     (%rcx,%rsi,8), %r11     # dst row 1

    mov     %rsi, %r8
    sub     $2, %r8                 # row counter = n-2
    test    %r8, %r8
    jz      half_step_done          # n >= 3, so not taken, but safe

row_loop:
    # vectorized column loop (4 doubles per iteration)
    mov     $1, %r9                 # j = 1
    cmp     %r13, %r9
    jge     scalar_loop

vector_loop:
    vmovupd (%r10,%r9,8), %ymm0          # center
    vmovupd -8(%r10,%r9,8), %ymm1        # left
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r10,%r9,8), %ymm1         # right
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rbx,%r9,8), %ymm1          # up
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r12,%r9,8), %ymm1          # down
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0         # * 0.2
    vmovupd %ymm0, (%r11,%r9,8)          # store
    add     $4, %r9
    cmp     %r13, %r9
    jl      vector_loop

scalar_loop:
    mov     %rsi, %rax
    sub     $2, %rax                # rax = n-2 (last interior column)
    cmp     %rax, %r9
    jg      row_advance

    vmovsd  (%r10,%r9,8), %xmm0           # center
    vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0  # left
    vaddsd  8(%r10,%r9,8), %xmm0, %xmm0   # right
    vaddsd  (%rbx,%r9,8), %xmm0, %xmm0    # up
    vaddsd  (%r12,%r9,8), %xmm0, %xmm0    # down
    vmulsd  %xmm15, %xmm0, %xmm0          # * 0.2
    vmovsd  %xmm0, (%r11,%r9,8)           # store
    inc     %r9
    jmp     scalar_loop

row_advance:
    lea     (%r10,%rsi,8), %r10     # advance src row i
    lea     (%rbx,%rsi,8), %rbx     # advance src row i-1
    lea     (%r12,%rsi,8), %r12     # advance src row i+1
    lea     (%r11,%rsi,8), %r11     # advance dst row i
    dec     %r8
    jnz     row_loop

half_step_done:
    xchg    %rdx, %rcx              # swap source and destination
    dec     %rdi
    jnz     half_step_loop

    vzeroupper
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size jacobi2d, .-jacobi2d

.section .rodata
.align 8
const_0_2:
    .double 0.2
