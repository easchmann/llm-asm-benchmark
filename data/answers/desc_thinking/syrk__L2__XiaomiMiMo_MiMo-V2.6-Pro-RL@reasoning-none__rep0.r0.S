    .text
    .globl syrk
syrk:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    # Save Alpha, XMM0->YMM0 for later
    vbroadcastsd	%xmm0, %ymm0

    # Arguments
    movq	%rdi, %r12		# r12 = n
    movq	%rsi, %r13		# r13 = m
    # xmm1 = Beta
    # rdx = C
    # rcx = A

    # Constants
    movl    $1, %eax
    movd	%eax, %xmm8
    vpermq  $0, %ymm8, %ymm8	# ymm8 = 1.0 (64-bit?)

    # Zero registers
    vzeroall

    pxor    %xmm8, %xmm8
    pcmpeqw %xmm8, %xmm8
    psllq   $54, %xmm8
    psrlq   $2, %xmm8
    vinsertf128 $1, %xmm8, %ymm8, %ymm8	# ymm8 = 1.0

    # ymm9 = Alpha
    vmovapd %ymm0, %ymm9

    # ymm10 = Beta
    vbroadcastsd	%xmm1, %ymm10

    pxor    %ymm11, %ymm11	# ymm11 = 0.0

    # ymm12 = 0x8000000000000000
    vpcmpeqw	%ymm0, %ymm0, %ymm0
    vpsllq	$63, %ymm0, %ymm12

    # ymm13 = Shuffle mask 0 0 2 2
    movabsq	$0x0202000000000000, %rax
    movq	%rax, %rdi
    movq	%rax, %r9
    vlddqu	(%rsp), %ymm13  # This was sloppy, let's use direct constant

    .data
mask_shuf:
    .quad 0x0202000000000000
    .quad 0x0202000000000000
    .text
    vmovdqu mask_shuf(%rip), %ymm13

    # ymm14 = Shuffle mask 0 2 4 6
    .data
mask_ev:
    .quad 0x0000000000000000
    .quad 0x0000000000000002
    .quad 0x0000000000000004
    .quad 0x0000000000000006
    .text
    vmovdqu mask_ev(%rip), %ymm14

    # ymm15 = Mask 0 0 4 4
    .data
mask_0044:
    .quad 0x0000000000000000
    .quad 0x0000000000000000
    .quad 0x0000000000000004
    .quad 0x0000000000000004
    .text
    vmovdqu mask_0044(%rip), %ymm15

    # Loop variables
    movq    $0, %r14        # i = 0
.loop_i:
    cmpq    %r12, %r14
    jge     .done

    movq    $0, %r15        # k = 0
    vmovapd %ymm9, %ymm3    # ymm3 = Alpha
    vmovapd %ymm10, %ymm4   # ymm4 = Beta

    movq    %r14, %rdi
    imulq   %r13, %rdi      # rdi = i * m
    leaq    (%rcx, %rdi, 8), %rbx # rbx = A + (i * m)
    
    # Inner loop for k
    movq    %r13, %r8
    sarq    $1, %r8         # m/2
    jz      .k_odd          # if m < 2

.loop_k:
    vfmadd231pd (%rbx), %ymm3, %ymm4
    addq    $4, %r15
    addq    $32, %rbx
    cmpq    %r8, %r15
    jl      .loop_k

.k_odd:
    # remainder
    movq    %r13, %rax
    andq    $1, %rax
    jz      .k_done
    vfmadd231sd (%rbx), %xmm3, %xmm4

.k_done:
    # Now we have result in ymm4
    # Store result
    
    # Store C[i, i] (using scalar op)
    movq    %r14, %rdi
    imulq   %r12, %rdi
    addq    %r14, %rdi
    vmovsd  %xmm4, (%rdx, %rdi, 8)
    
    # Store C[i+1, i] if exists
    leaq    1(%r14), %rax
    cmpq    %r12, %rax
    jge     .store_end
    
    movq    %rax, %rdi
    imulq   %r12, %rdi
    addq    %r14, %rdi
    vextractf128 $1, %ymm4, %xmm5 # xmm5[0] is element 2
    vmovsd  %xmm5, (%rdx, %rdi, 8)
    
    # Store C[i+2, i] if exists
    leaq    2(%r14), %rax
    cmpq    %r12, %rax
    jge     .store_end
    
    movq    %rax, %rdi
    imulq   %r12, %rdi
    addq    %r14, %rdi
    vmovsd  %xmm4, (%rdx, %rdi, 8) # element 1? No, 3? Wait.
    # Wait, %ymm4 layout is [e0, e1, e2, e3].
    # C[i, i] <- e0
    # C[i+1, i] <- e1
    # C[i+2, i] <- e2
    # C[i+3, i] <- e3

    # Correct Storing Logic:
.store_end:
    # Store C[i+2, i] (Element 2 is in high lane, lower part)
    # Element 1 is in low lane, high part
    
    movq    %r14, %rax
    addq    $2, %rax
    cmpq    %r12, %rax
    jge     .next_i
    
    movq    %r14, %rdi
    addq    $2, %rdi
    imulq   %r12, %rdi
    addq    %r14, %rdi
    vextractf128 $1, %ymm4, %xmm5
    vmovsd  %xmm5, (%rdx, %rdi, 8) # C[i+2, i] = elem 2

    # Store C[i+1, i] (Element 1 is in low lane, high part)
    movq    %r14, %rax
    addq    $1, %rax
    cmpq    %r12, %rax
    jge     .next_i
    
    movq    %r14, %rdi
    addq    $1, %rdi
    imulq   %r12, %rdi
    addq    %r14, %rdi
    vunpckhpd %xmm4, %xmm4, %xmm5 # e1
    vmovsd  %xmm5, (%rdx, %rdi, 8)

.next_i:
    addq    $1, %r14
    jmp     .loop_i

.done:
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .section .note.GNU-stack,"",@progbits
