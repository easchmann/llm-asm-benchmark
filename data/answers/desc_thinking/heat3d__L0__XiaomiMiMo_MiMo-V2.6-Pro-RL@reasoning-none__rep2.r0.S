.intel_syntax noprefix
.text
.globl heat3d

# System V: edi = tsteps, esi = n, rdx = A, rcx = B
heat3d:
    # Save callee-saved registers
    push    rbp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15

    mov     r12, rdi            # tsteps
    mov     r13, rsi            # n
    mov     r14, rdx            # A
    mov     r15, rcx            # B

    # Compute n² in rbx and n²*8 in r10, n*8 in r11
    mov     rax, r13
    imul    rax, r13            # n²
    mov     rbx, rax
    imul    rax, 8              # n²*8
    mov     r10, rax
    mov     rax, r13
    imul    rax, 8
    mov     r11, rax            # n*8

    # Precompute 0.125 constant in xmm0
    vbroadcastsd ymm10, qword ptr [rip + .LC0]
    vmovsd  xmm0, [.LC1]
    vbroadcastsd ymm0, [.LC1]
    vbroadcastsd ymm11, [.LC2]

.tloop_start:
    test    r12, r12
    jle     .done

    # --- Pass 1: B = f(A) ---
    mov     rcx, r14            # source = A
    mov     rdi, r15            # dest = B
    call    .dopass

    # --- Pass 2: A = f(B) ---
    mov     rcx, r15
    mov     rdi, r14
    call    .dopass

    dec     r12
    jmp     .tloop_start

.done:
    vzeroupper
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret

# rcx = src, rdi = dst; uses r13=n, r10=n²*8, r11=n*8
.dopass:
    push    rbp
    push    rbx
    push    r8
    push    r9

    # i = 1
    mov     r8, 1
.i_loop:
    mov     rax, r13
    sub     rax, 2              # n-2
    cmp     r8, rax
    jg      .i_done

    # j = 1
    mov     r9, 1
.j_loop:
    cmp     r9, rax
    jg      .j_done

    # Base index for (i,j,0): (i*n + j)*n
    mov     rbx, r8
    imul    rbx, r13
    add     rbx, r9
    imul    rbx, r13
    imul    rbx, 8              # byte offset for (i,j,0)

    # k = 1
    mov     rbp, 1
.k_loop:
    mov     rsi, r13
    sub     rsi, 2              # n-2
    cmp     rbp, rsi
    jg      .k_done

    # Compute dst offset
    mov     rsi, rbx
    add     rsi, rbp
    shl     rsi, 3              # byte offset for (i,j,k) in dst

    # src pointers:
    # src-8      = A[i,j,k-1]
    # src+0      = A[i,j,k]
    # src+8      = A[i,j,k+1]
    # src-n*8    = A[i,j-1,k]
    # src+n*8    = A[i,j+1,k]
    # src-n²*8   = A[i-1,j,k]
    # src+n²*8   = A[i+1,j,k]

    lea     rbx, [rsi + rcx]    # address of src[i,j,k]

    # Load center
    vmovsd  xmm1, [rbx]          # A[i,j,k]

    # Compute 0.125 * (A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k])
    vmovsd  xmm2, [rbx + r10]    # A[i+1,j,k]
    vmovsd  xmm3, [rbx - r10]    # A[i-1,j,k]
    vaddsd  xmm2, xmm2, xmm3
    vsubsd  xmm2, xmm2, xmm1
    vsubsd  xmm2, xmm2, xmm1     # xmm2 = a+1 + a-1 - 2*center
    vmulsd  xmm2, xmm2, [rip+.LC0] # *0.125

    # Compute 0.125 * (A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k])
    vmovsd  xmm3, [rbx + r11]    # A[i,j+1,k]
    vmovsd  xmm4, [rbx - r11]    # A[i,j-1,k]
    vaddsd  xmm3, xmm3, xmm4
    vsubsd  xmm3, xmm3, xmm1
    vsubsd  xmm3, xmm3, xmm1     # xmm3 = a+1 + a-1 - 2*center
    vmulsd  xmm3, xmm3, [rip+.LC0]

    # Compute 0.125 * (A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1])
    vmovsd  xmm4, [rbx + 8]      # A[i,j,k+1]
    vmovsd  xmm5, [rbx - 8]      # A[i,j,k-1]
    vaddsd  xmm4, xmm4, xmm5
    vsubsd  xmm4, xmm4, xmm1
    vsubsd  xmm4, xmm4, xmm1
    vmulsd  xmm4, xmm4, [rip+.LC0]

    # Sum: result = 0.125*(i-dir) + 0.125*(j-dir) + 0.125*(k-dir) + center
    vaddsd  xmm2, xmm2, xmm3
    vaddsd  xmm2, xmm2, xmm4
    vaddsd  xmm2, xmm2, xmm1

    vmovsd  [rsi + rdi], xmm2

    inc     rbp
    jmp     .k_loop

.k_done:
    inc     r9
    jmp     .j_loop

.j_done:
    inc     r8
    jmp     .i_loop

.i_done:
    pop     r9
    pop     r8
    pop     rbx
    pop     rbp
    ret

.section    .rodata
.align 8
.LC0:   .double 0.125
.LC1:   .double 2.0
.LC2:   .double 0.0
