    .text
    .globl heat3d

heat3d:
    # Save callee-saved registers
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Arguments:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    mov     %rdi, %r12          # r12 = tsteps
    mov     %rsi, %r13          # r13 = n
    mov     %rdx, %r14          # r14 = A
    mov     %rcx, %r15          # r15 = B

    # Loop counter for tsteps
    mov     $1, %rbx
.Ltstep_loop:
    cmp     %r12, %rbx
    jg      .Ltstep_end

    # Step from A to B
    mov     %r14, %rdi          # src = A
    mov     %r15, %rsi          # dst = B
    mov     %r13, %rdx          # n
    call    .step

    # Step from B to A
    mov     %r15, %rdi          # src = B
    mov     %r14, %rsi          # dst = A
    mov     %r13, %rdx          # n
    call    .step

    inc     %rbx
    jmp     .Ltstep_loop
.Ltstep_end:

    # Restore callee-saved
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

# Helper function: performs one heat3d step
# Inputs: rdi = src, rsi = dst, rdx = n
# Clobbers r8-r11, xmm0-xmm9 (caller‑saved)
# Saves/restores rbx, r12-r15
.step:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdx, %r8           # r8  = n
    mov     %r8, %rax
    imul    %r8, %rax           # rax = n²
    mov     %rax, %r9           # r9  = n²
    mov     %r8, %rax
    sub     $2, %rax
    mov     %rax, %r15          # r15 = n-2

    # Load constants
    movsd   .Lconst_quarter(%rip), %xmm8   # 0.25
    movsd   .Lconst_eighth(%rip), %xmm9    # 0.125

    # Outer loop over i
    mov     $1, %r12            # i = 1
.Li_loop:
    cmp     %r15, %r12
    jg      .Lstep_done

    # i*n²
    mov     %r12, %rax
    imul    %r9, %rax
    mov     %rax, %r10          # r10 = i*n²

    # Middle loop over j
    mov     $1, %r13            # j = 1
.Lj_loop:
    cmp     %r15, %r13
    jg      .Lnext_i

    # base_offset = i*n² + j*n
    mov     %r13, %rax
    imul    %r8, %rax
    add     %r10, %rax
    mov     %rax, %rcx          # rcx = base_offset

    # Inner loop over k
    mov     $1, %r14            # k = 1
.Lk_loop:
    cmp     %r15, %r14
    jg      .Lnext_j

    # offset = base_offset + k
    mov     %rcx, %rax
    add     %r14, %rax

    # Load center, left, right
    movsd   (%rdi,%rax,8), %xmm0
    movsd   -8(%rdi,%rax,8), %xmm1
    movsd   8(%rdi,%rax,8), %xmm2

    # Load up_i (offset - n²)
    mov     %rax, %rbx
    sub     %r9, %rbx
    movsd   (%rdi,%rbx,8), %xmm3

    # Load down_i (offset + n²)
    mov     %rax, %rbx
    add     %r9, %rbx
    movsd   (%rdi,%rbx,8), %xmm4

    # Load up_j (offset - n)
    mov     %rax, %rbx
    sub     %r8, %rbx
    movsd   (%rdi,%rbx,8), %xmm5

    # Load down_j (offset + n)
    mov     %rax, %rbx
    add     %r8, %rbx
    movsd   (%rdi,%rbx,8), %xmm6

    # Sum neighbors: left+right+up_i+down_i+up_j+down_j
    movaps  %xmm1, %xmm7
    addsd   %xmm2, %xmm7
    addsd   %xmm3, %xmm7
    addsd   %xmm4, %xmm7
    addsd   %xmm5, %xmm7
    addsd   %xmm6, %xmm7

    # result = 0.25*center + 0.125*sum
    mulsd   %xmm8, %xmm0
    mulsd   %xmm9, %xmm7
    addsd   %xmm7, %xmm0

    # store to dst[offset]
    movsd   %xmm0, (%rsi,%rax,8)

    inc     %r14
    jmp     .Lk_loop
.Lnext_j:
    inc     %r13
    jmp     .Lj_loop
.Lnext_i:
    inc     %r12
    jmp     .Li_loop
.Lstep_done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .section .rodata
    .p2align 3
.Lconst_quarter:
    .double 0.25
.Lconst_eighth:
    .double 0.125
