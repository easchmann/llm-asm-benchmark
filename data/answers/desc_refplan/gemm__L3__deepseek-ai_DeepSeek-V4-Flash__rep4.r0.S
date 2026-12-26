    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq   %rbx
    vzeroupper

    # Keep nj for loop bound, compute nj & ~3 for vector part end
    movq    %rsi, %rbx          # rbx = nj
    andq    $-4, %rbx           # rbx = nj & ~3 (vector part end)

    # Broadcast beta to ymm5 (we'll need it for scaling C)
    vbroadcastsd %xmm1, %ymm5   # ymm5 = beta (4 copies)

    # Outer loop over rows of C
    xorl    %edi, %edi          # i = 0
.Lrow_loop:
    cmpq    %rdi, %rdi          # placeholders (avoid)
    cmpq    %rsi, %rdi          # compare i with nj? Not needed, we already have rdi as row counter.
    # We need a separate row counter; let's reload from a local variable approach.
    # But rdi is used for row index; we’ll maintain it in another register.
    # Let's fix: use r12 for row loop? r12 is callee-saved; we didn't save it.
    # Simpler: use rax for row index, but we planned rdi counts rows.
    # Use rdx? No.
    # We can use r12 but need to save/restore it. Let's push it as well.
    # Actually we can use rdi as row index safely because it's not col index.
    # Let's structure loops cleanly.

    # Method: use rdi as row counter (0 to ni-1), using push/pop to save ni.
    # We'll store ni in a stack slot.

    # Simplify: 
    #   push r12, push r13, push r14, push r15 ?  Might be overkill.
    # We'll keep rdi as row index and use the stack for loop bounds.

    # Let's declare local:  0(%rsp) for ni, 8(%rsp) for nj, 16(%rsp) for nk
    subq    $24, %rsp
    movq    %rdi, 0(%rsp)      # save original rdi as ni
    movq    %rsi, 8(%rsp)      # save nj
    movq    %rdx, 16(%rsp)     # save nk

    # Use r12 for row index (callee-saved)
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    xorl    %r12d, %r12d       # i = 0

.Lrow_loop:
    movq    0(%rsp), %rax      # ni
    cmpq    %rax, %r12
    jge     .Ldone

    # C row pointer = C + i*nj, with row stride 8*nj
    movq    %rcx, %r13         # r13 = C base
    movq    8(%rsp), %rax      # nj
    imulq   %r12, %rax         # i*nj
    leaq    (%rcx,%rax,8), %r13 # r13 = &C[i][0]

    # A row pointer = A + i*nk
    movq    %r8, %r14          # r14 = A base
    movq    16(%rsp), %rax     # nk
    imulq   %r12, %rax
    leaq    (%r8,%rax,8), %r14 # r14 = &A[i][0]

    # Step 1: scale C row by beta
    movq    8(%rsp), %rax      # nj
    xorl    %r15d, %r15d       # j = 0
    # vector part
    cmpq    %rbx, %r15
    jge     .Lscalar_scale
.Lvec_scale:
    vmovupd (%r13,%r15,8), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%r13,%r15,8)
    addq    $4, %r15
    cmpq    %rbx, %r15
    jl      .Lvec_scale
.Lscalar_scale:
    cmpq    %rax, %r15
    jge     .Lscale_done
.Lscal_scale_loop:
    vmovsd  (%r13,%r15,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%r13,%r15,8)
    incq    %r15
    cmpq    %rax, %r15
    jl      .Lscal_scale_loop
.Lscale_done:

    # Step 2: for k=0 to nk-1
    xorl    %r11d, %r11d       # k = 0
    movq    %r9, %r10          # r10 = B row pointer (start at B each row of A?)
    # Actually we need to advance by k*8*nj each time. We'll just compute.

.Lk_loop:
    movq    16(%rsp), %rax     # nk
    cmpq    %rax, %r11
    jge     .Lnext_row

    # s = alpha * A[i][k]
    vmovsd  (%r14,%r11,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # B row k: B + k*nj
    movq    8(%rsp), %rax     # nj
    imulq   %r11, %rax
    leaq    (%r9,%rax,8), %r10 # r10 = &B[k][0]

    # vector part over j
    xorl    %r15d, %r15d       # j = 0
    cmpq    %rbx, %r15
    jge     .Lscalar_mul
.Lvec_mul:
    vmovupd (%r10,%r15,8), %ymm3       # B[k][j]
    vmulpd  %ymm2, %ymm3, %ymm3       # s*B
    vmovupd (%r13,%r15,8), %ymm4       # C[i][j]
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%r15,8)
    addq    $4, %r15
    cmpq    %rbx, %r15
    jl      .Lvec_mul
.Lscalar_mul:
    cmpq    8(%rsp), %r15      # nj
    jge     .Lk_done
.Lscal_mul_loop:
    vmovsd  (%r10,%r15,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  (%r13,%r15,8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%r15,8)
    incq    %r15
    cmpq    8(%rsp), %r15
    jl      .Lscal_mul_loop
.Lk_done:
    incq    %r11
    jmp     .Lk_loop

.Lnext_row:
    incq    %r12
    jmp     .Lrow_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    addq    $24, %rsp
    vzeroupper
    popq    %rbx
    ret
    .size gemm, .-gemm
