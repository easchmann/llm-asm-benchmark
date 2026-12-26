.text
.globl trmm
.type trmm, @function

trmm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Args (System V): rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
    movq    %rdi, %r12      # m
    movq    %rsi, %r13      # n
    movq    %rdx, %r14      # A pointer
    movq    %rcx, %r15      # B pointer
    movsd   %xmm0, %xmm1    # alpha

    cmpq    $0, %r12
    jle     .Lret

    # Process i from 0 to m-1 (ascending)
    xorq    %r11, %r11      # i = 0

.Li_loop:
    cmpq    %r12, %r11
    jge     .Lret

    # For row i, compute B_new[i][j] = alpha * (B_orig[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B_orig[k][j])
    # Rows i+1..m-1 of B are still original at this point.

    xorq    %rax, %rax      # j = 0

.Lj_loop:
    cmpq    %r13, %rax
    jge     .Lnext_i

    # Pointer to B[i][j]
    movq    %r11, %rcx
    imulq   %r13, %rcx
    addq    %rax, %rcx
    leaq    (%r15,%rcx,8), %r14    # No, r14 is A. Use rax or another reg.
    
    # Let me use different registers. r14=A, r15=B. I need a temp pointer.
    # Save B[i][j] address in rbx? No, rbx is saved. Let me use %r14 temporarily... no.
    # Let me use %rax for the index and compute address each time.
    
    # B[i][j] address:
    movq    %r11, %rcx
    imulq   %r13, %rcx
    addq    %rax, %rcx
    leaq    (%r15,%rcx,8), %rcx    # rcx = &B[i][j]
    
    # Load B[i][j] into xmm2
    movsd   (%rcx), %xmm2
    
    # sum = 0
    xorpd   %xmm3, %xmm3
    
    # k from i+1 to m-1
    movq    %r11, %rbx
    incq    %rbx                    # k = i+1

.Lk_loop:
    cmpq    %r12, %rbx
    jge     .Lk_done

    # A[k][i] at A + (k*m + i)
    movq    %rbx, %r11              # temp, but r11 is i! Conflict.
    
    # I need a separate register for k. Let me push/pop or use a different scheme.
    # Let me use %r10 or... actually, I only have rax, rbx, rcx, rdx, rsi, rdi, r8-r11, r12-r15.
    # I'm using r11 for i, r12 for m, r13 for n, r14 for A, r15 for B, rax for j, rbx for k.
    # rcx, rdx, rsi, rdi are free-ish (args already saved).
    
    # Let me redo register allocation:
    # r12 = m, r13 = n, r14 = A, r15 = B, r11 = i, rax = j, rbx = k
    # Use rcx, rdx for temporaries.
    
    # A[k][i]: address = A + (k*m + i)*8
    movq    %rbx, %rcx
    imulq   %r12, %rcx
    addq    %r11, %rcx
    leaq    (%r14,%rcx,8), %rcx
    movsd   (%rcx), %xmm4
    
    # B[k][j]: address = B + (k*n + j)*8
    movq    %rbx, %rcx
    imulq   %r13, %rcx
    addq    %rax, %rcx
    leaq    (%r15,%rcx,8), %rcx
    movsd   (%rcx), %xmm5
    
    # sum += A[k][i] * B[k][j]
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3
    
    incq    %rbx
    jmp     .Lk_loop

.Lk_done:
    # B[i][j] = alpha * (B[i][j] + sum)
    addsd   %xmm3, %xmm2
    mulsd   %xmm1, %xmm2
    
    # Need to write back to B[i][j]. But rcx was clobbered.
    # Recompute the address.
    movq    %r11, %rcx
    imulq   %r13, %rcx
    addq    %rax, %rcx
    leaq    (%r15,%rcx,8), %rcx
    movsd   %xmm2, (%rcx)
    
    incq    %rax
    jmp     .Lj_loop

.Lnext_i:
    incq    %r11
    jmp     .Li_loop

.Lret:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmm, .-trmm
