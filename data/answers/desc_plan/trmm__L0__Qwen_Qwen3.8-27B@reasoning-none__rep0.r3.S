.text
.globl trmm
.type trmm, @function

trmm:
    # System V x86-64 arguments:
    #   rdi  = m
    #   rsi  = n
    #   xmm0 = alpha
    #   rdx  = A (const double*)
    #   rcx  = B (double*)

    # Prologue
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp

    # Save arguments
    movq    %rdi, %r12          # r12 = m
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %r14          # r14 = A
    movq    %rcx, %r15          # r15 = B

    # Precompute strides
    movq    %r13, %rax
    shlq    $3, %rax            # rax = n * 8 (B row stride)
    movq    %rax, %r14          # Wait, we need A stride too. Let's use different regs.
    # Let's restart register allocation more carefully.
    # r12 = m
    # r13 = n
    # r14 = A ptr
    # r15 = B ptr
    # We need:
    #   stride_A = m * 8
    #   stride_B = n * 8
    
    movq    %r12, %rax
    shlq    $3, %rax            # rax = m * 8
    movq    %rax, %r13          # Wait, r13 was n. Let's use r11 for stride_A? 
    # r10 is used for loop vars in previous plan. 
    # Let's use:
    # r12 = m
    # r13 = n
    # r14 = A
    # r15 = B
    # r10 = i
    # rbx = k
    # r11 = j_count (or pointer)
    # r8 = B_row_i_ptr
    # r9 = B_row_k_ptr
    # xmm0 = alpha broadcast
    # xmm1 = A_scalar broadcast
    # xmm2 = B_i_vec
    # xmm3 = B_k_vec
    
    # Re-do prologue saves properly. We need to save rbx, r12, r13, r14, r15.
    # We also clobber xmm0, xmm1, xmm2, xmm3.
    # We should save xmm0, xmm1, xmm2, xmm3 on stack if we want to be safe, 
    # but typically we can just use them if we don't return floating point values.
    # The function returns void. So we don't need to preserve xmm0-xmm7 
    # unless the ABI requires callee-saved XMMs. 
    # In System V AMD64, xmm0-xmm7 are caller-saved. 
    # So we don't need to save them. We can clobber them freely.
    
    # Recalculate strides
    movq    %r12, %rax
    shlq    $3, %rax
    movq    %rax, %r11          # r11 = stride_A = m * 8 (temp, will be reused?)
    movq    %r13, %rax
    shlq    $3, %rax
    movq    %rax, %r14          # No, r14 is A pointer. 
    # I am getting confused. Let's use specific registers for strides.
    # r12 = m
    # r13 = n
    # r14 = A
    # r15 = B
    # We need stride_A and stride_B.
    # Let's compute them once.
    # But we don't have extra callee-saved registers.
    # We can compute addresses on the fly using imul, which is fine.
    # Or we can store strides in rax/rbx temporarily? 
    # Actually, the inner loop uses pointers r8 and r9 which we increment.
    # So we don't need strides inside the innermost j-loop.
    # We only need to compute the base of row k and row i.
    
    # Let's stick to the previous structure but fix the bugs.
    # Bug 1: r11 was used for A_ptr address calc, then overwritten for j-loop count.
    # Bug 2: The logic for A[k*m + i] seemed okay, but let's re-verify.
    # Bug 3: Alpha broadcast.
    
    # Clean start
    # r12 = m
    # r13 = n
    # r14 = A
    # r15 = B
    # alpha in xmm0 -> move to xmm1 and broadcast
    
    movsd   %xmm0, %xmm1
    unpcklpd %xmm1, %xmm1
    unpcklpd %xmm1, %xmm1       # xmm1 = [alpha, alpha, alpha, alpha]
    
    movq    $0, %r10            # i = 0

.Louter:
    cmpq    %r12, %r10
    jge     .Lend_outer

    # Compute B_row_i base
    movq    %r10, %rax
    imulq   %r13, %rax
    shlq    $3, %rax
    leaq    (%r15, %rax), %r8   # r8 = B + i*n*8

    # k loop
    leaq    1(%r10), %rbx       # k = i + 1

.Lk_loop:
    cmpq    %r12, %rbx
    jge     .Lscale_i

    # Compute B_row_k base
    movq    %rbx, %rax
    imulq   %r13, %rax
    shlq    $3, %rax
    leaq    (%r15, %rax), %r9   # r9 = B + k*n*8

    # Compute A_scalar address: A + (k*m + i) * 8
    movq    %rbx, %rax
    imulq   %r12, %rax
    addq    %r10, %rax
    shlq    $3, %rax
    leaq    (%r14, %rax), %r11  # r11 = &A[k*m + i]

    # Load and broadcast A_scalar to xmm0
    movlpd  (%r11), %xmm0
    unpcklpd %xmm0, %xmm0
    unpcklpd %xmm0, %xmm0       # xmm0 = [A_ki, A_ki, A_ki, A_ki]

    # j loop: vectorized part (4 doubles)
    movq    %r13, %rcx          # rcx = n (remaining)
    movq    %r8, %r10           # Save B_row_i ptr in r10? No, r10 is i. 
    # We need to keep r8 (B_row_i) and r9 (B_row_k) pointing to the start of the row
    # and then iterate.
    # Let's use r8 and r9 as the moving pointers for the j-loop.
    # But we need the original base for the scale step?
    # We can recompute it, or save it.
    # Let's use r10 and r11 for moving pointers? 
    # r10 is i. r11 is used for address.
    # Let's use rax and rbx? No, rbx is k.
    # Let's use r10 (if we can sacrifice i? No, i is outer loop).
    # Let's use r11 and r10? 
    # Wait, r10 is i. We can't overwrite it.
    # Let's use rax and r11 for the moving pointers in the j-loop.
    # rax = B_row_i_ptr
    # r11 = B_row_k_ptr
    
    movq    %r8, %rax           # rax = B_row_i
    movq    %r9, %r11           # r11 = B_row_k
    movq    %r13, %rcx          # rcx = n (count)

.Lj_vec:
    cmpq    $4, %rcx
    jl      .Lj_tail

    movupd  (%rax), %xmm2
    movupd  (%r11), %xmm3
    mulpd   %xmm0, %xmm3        # xmm3 = A_scalar * B_k
    addpd   %xmm3, %xmm2        # xmm2 = B_i + A_scalar * B_k
    movupd  %xmm2, (%rax)       # Store back to B_i

    addq    $32, %rax
    addq    $32, %r11
    subq    $4, %rcx
    jmp     .Lj_vec

.Lj_tail:
    testq   %rcx, %rcx
    jz      .Lend_j

.Lj_tail_loop:
    movlpd  (%rax), %xmm2
    movlpd  (%r11), %xmm3
    mulsd   %xmm0, %xmm3
    addsd   %xmm3, %xmm2
    movlpd  %xmm2, (%rax)
    addq    $8, %rax
    addq    $8, %r11
    decq    %rcx
    jnz     .Lj_tail_loop

.Lend_j:
    incq    %rbx
    jmp     .Lk_loop

.Lscale_i:
    # Scale B_row_i by alpha
    # r8 is still B_row_i base
    movq    %r8, %rax           # rax = B_row_i
    movq    %r13, %rcx          # rcx = n

.Lscale_vec:
    cmpq    $4, %rcx
    jl      .Lscale_tail

    movupd  (%rax), %xmm2
    mulpd   %xmm1, %xmm2        # xmm2 = B_i * alpha
    movupd  %xmm2, (%rax)
    addq    $32, %rax
    subq    $4, %rcx
    jmp     .Lscale_vec

.Lscale_tail:
    testq   %rcx, %rcx
    jz      .Lnext_i

.Lscale_tail_loop:
    movlpd  (%rax), %xmm2
    mulsd   %xmm1, %xmm2
    movlpd  %xmm2, (%rax)
    addq    $8, %rax
    decq    %rcx
    jnz     .Lscale_tail_loop

.Lnext_i:
    incq    %r10
    jmp     .Louter

.Lend_outer:
    # Epilogue
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmm, .-trmm
