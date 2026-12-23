    .text
    .globl trmm
    .type trmm, @function

trmm:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp       # alignment

    # Arguments:
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    movq    %rdi, %r12     # m
    movq    %rsi, %r13     # n
    movq    %rdx, %r14     # A
    movq    %rcx, %r15     # B

    # Broadcast alpha to ymm0 (first 4 doubles)
    vbroadcastsd %xmm0, %ymm0

    # Outer loop over i (rows of output)
    xorq    %rbx, %rbx     # i = 0
.Louter_loop:
    cmpq    %r12, %rbx
    jge     .Ldone

    # Inner loop over j (columns)
    xorq    %rsi, %rsi     # j = 0
.Linner_loop:
    cmpq    %r13, %rsi
    jge     .Lnext_i

    # Compute base offsets
    # B[i*n + j] = B + (i*n + j)*8
    movq    %rbx, %rax     # i
    imulq   %r13, %rax     # i*n
    addq    %rsi, %rax     # i*n + j
    leaq    (%r15,%rax,8), %r10   # &B[i*n + j]

    # Load current B[i*n + j]
    movsd   (%r10), %xmm1

    # Inner loop over k from i+1 to m-1
    movq    %rbx, %rcx     # k = i+1
    incq    %rcx
.Lk_loop:
    cmpq    %r12, %rcx
    jge     .Lapply_alpha

    # A[k*m + i] address
    movq    %rcx, %rax     # k
    imulq   %r12, %rax     # k*m
    addq    %rbx, %rax     # + i
    leaq    (%r14,%rax,8), %r11   # &A[k*m + i]

    # B[k*n + j] address
    movq    %rcx, %rax     # k
    imulq   %r13, %rax     # k*n
    addq    %rsi, %rax     # + j
    leaq    (%r15,%rax,8), %rdx   # &B[k*n + j]

    # Load values and multiply-add
    movsd   (%r11), %xmm2  # A[k*m + i]
    movsd   (%rdx), %xmm3  # B[k*n + j]
    mulsd   %xmm3, %xmm2   # * B[k*n + j]
    addsd   %xmm2, %xmm1   # acc += product

    incq    %rcx
    jmp     .Lk_loop

.Lapply_alpha:
    # B[i*n + j] = alpha * B[i*n + j]
    vcvtsd2ss %xmm1, %xmm1, %xmm1  # convert to float (for alpha multiplication - not needed, but keep precision)
    # Actually multiply by alpha (double)
    vfmadd231sd %xmm0, %xmm1, %xmm1  # Use FMA if available
    # But for portability, use simple multiply
    # Since we don't know if FMA is available, use:
    mulsd   %xmm0, %xmm1

    # Store result
    movsd   %xmm1, (%r10)

    incq    %rsi
    jmp     .Linner_loop

.Lnext_i:
    incq    %rbx
    jmp     .Louter_loop

.Ldone:
    # Restore registers and return
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size trmm, .-trmm
