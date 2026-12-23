.section .text
.globl mm2
.type mm2, @function

mm2:
    # Prologue
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save arguments
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A
    # Stack args: 16(%rbp)=B, 24(%rbp)=C, 32(%rbp)=D
    
    movq  16(%rbp), %r10     # B
    movq  24(%rbp), %r11     # C
    movq  32(%rbp), %rbx     # D
    
    movq  %rdi, %r12         # ni
    movq  %rsi, %r13         # nj
    movq  %rdx, %r14         # nk
    movq  %rcx, %r15         # nl

    # ---- Step 1: tmp = alpha * (A * B) ----
    xorl  %ebp, %ebp         # i = 0
.Li_loop:
    cmpq  %r12, %rbp
    jge   .Li_done
    
    # base address for tmp[i][:]
    movq  %r13, %rax
    imulq %rbp, %rax
    leaq  (%r8,%rax,8), %r9   # tmp_i = tmp + i*nj
    
    # base address for A[i][:]
    movq  %r14, %rax
    imulq %rbp, %rax
    leaq  (%r9,%rax,8), %rsi  # A_i = A + i*nk (temporarily in rsi, will fix)
    
    # Actually save A_i in a register we can use
    movq  %rax, %rbx          # save i*nk
    leaq  (%r9,%rbx,8), %rsi  # A_i = A + i*nk
    
    xorl  %ecx, %ecx          # j = 0
.Lj_loop:
    cmpq  %r13, %rcx
    jge   .Lj_done
    
    # Compute tmp[i][j] = 0
    leaq  (%r9,%rcx,8), %rdx  # addr = tmp_i + j*8
    xorpd %xmm2, %xmm2        # sum = 0
    
    xorl  %edi, %edi          # k = 0
.Lk_loop:
    cmpq  %r14, %rdi
    jge   .Lk_done
    
    # A[i][k] = A_i[k]
    movsd (%rsi,%rdi,8), %xmm3
    
    # B[k][j]
    movq  %r13, %rax
    imulq %rdi, %rax
    addq  %rcx, %rax
    movsd (%r10,%rax,8), %xmm4
    
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    
    incq  %rdi
    jmp   .Lk_loop
.Lk_done:
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%rdx)
    
    incq  %rcx
    jmp   .Lj_loop
.Lj_done:
    incq  %rbp
    jmp   .Li_loop
.Li_done:

    # ---- Step 2: D = beta*D + tmp*C ----
    xorl  %ebp, %ebp          # i = 0
.Li2_loop:
    cmpq  %r12, %rbp
    jge   .Li2_done
    
    # base for tmp[i][:]
    movq  %r13, %rax
    imulq %rbp, %rax
    leaq  (%r8,%rax,8), %rsi  # tmp_i = tmp + i*nj
    
    # base for D[i][:]
    movq  %r15, %rax
    imulq %rbp, %rax
    leaq  (%rbx,%rax,8), %rdi # D_i = D + i*nl
    
    xorl  %ecx, %ecx          # l = 0
.Ll_loop:
    cmpq  %r15, %rcx
    jge   .Ll_done
    
    # Start with beta*D[i][l]
    movsd (%rdi,%rcx,8), %xmm3
    mulsd %xmm1, %xmm3
    
    xorpd %xmm4, %xmm4        # sum = 0
    
    xorl  %edx, %edx          # j = 0
.Lj2_loop:
    cmpq  %r13, %rdx
    jge   .Lj2_done
    
    # tmp[i][j]
    movsd (%rsi,%rdx,8), %xmm5
    
    # C[j][l]
    movq  %r15, %rax
    imulq %rdx, %rax
    addq  %rcx, %rax
    movsd (%r11,%rax,8), %xmm6
    
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm4
    
    incq  %rdx
    jmp   .Lj2_loop
.Lj2_done:
    addsd %xmm4, %xmm3
    movsd %xmm3, (%rdi,%rcx,8)
    
    incq  %rcx
    jmp   .Ll_loop
.Ll_done:
    incq  %rbp
    jmp   .Li2_loop
.Li2_done:

    # Epilogue
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret

.size mm2, .-mm2
