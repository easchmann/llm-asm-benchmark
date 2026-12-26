.text
.globl syrk
.type syrk, @function
syrk:
    # Save callee-saved registers
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbx

    # Move arguments to callee-saved registers for safekeeping
    mov     %rdi, %r12        # n
    mov     %rsi, %r13        # m
    mov     %r8,  %r14        # C
    mov     %r9,  %r15        # A

    # Broadcast alpha and beta to full YMM registers
    vbroadcastsd    %xmm0, %ymm0          # alpha
    vbroadcastsd    %xmm1, %ymm1          # beta

    # Build constant index vector for gather: [0, m, 2m, 3m] (64-bit integers)
    sub     $32, %rsp
    movq    $0, (%rsp)
    movq    %r13, 8(%rsp)
    leaq    (%r13,%r13), %rax
    movq    %rax, 16(%rsp)
    leaq    (%rax,%r13), %rax
    movq    %rax, 24(%rsp)
    vmovdqu (%rsp), %ymm5
    add     $32, %rsp

    # Build increment vector [4*m, 4*m, 4*m, 4*m]
    leaq    (%r13,%r13,3), %rbx         # rbx = 4*m
    vmovq   %rbx, %xmm7
    vpbroadcastq    %xmm7, %ymm7

    # Outer loop over i (0 .. n-1)
    xor     %rcx, %rcx                  # i = 0
.outer_loop:
    cmp     %r12, %rcx
    jge     .outer_done

    # Compute base address of row i of C: C + i*n*8
    mov     %rcx, %rax
    imul    %r12, %rax
    leaq    (%r14,%rax,8), %rsi         # rsi = C_row_i

    # Compute base address of row i of A: A + i*m*8
    mov     %rcx, %rax
    imul    %r13, %rax
    leaq    (%r15,%rax,8), %rdi         # rdi = A_row_i

    # Scale lower triangle of row i (C[i,0..i]) by beta
    xor     %rax, %rax                  # j0 = 0
.scale_loop:
    cmp     %rcx, %rax
    jg      .scale_done
    leaq    3(%rax), %r8
    cmp     %rcx, %r8
    jle     .scale_vec

.scale_scalar:
    vmovsd  (%rsi,%rax,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rsi,%rax,8)
    inc     %rax
    cmp     %rcx, %rax
    jle     .scale_scalar
    jmp     .scale_done

.scale_vec:
    vmovupd (%rsi,%rax,8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%rsi,%rax,8)
    add     $4, %rax
    jmp     .scale_loop
.scale_done:

    # Loop over k (0 .. m-1)
    xor     %rdx, %rdx                  # k = 0
.k_loop:
    cmp     %r13, %rdx
    jge     .k_done

    # Load A[i,k], compute alpha * A[i,k] and broadcast
    vmovsd  (%rdi,%rdx,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vbroadcastsd    %xmm2, %ymm2

    # Base address for gather: A + k*8 (points to A[0,k])
    leaq    (%r15,%rdx,8), %rbx

    # Inner loop over j (0 .. i) in chunks of 4
    xor     %rax, %rax                  # j0 = 0
    vpxor   %ymm6, %ymm6, %ymm6         # ymm6 = 0 (holds j0*m)
.j_loop:
    cmp     %rcx, %rax
    jg      .j_done

    leaq    3(%rax), %r8
    cmp     %rcx, %r8
    jle     .j_vec

.j_scalar:
    # Scalar update for one element
    vmovsd  (%rsi,%rax,8), %xmm3
    mov     %rax, %r9
    imul    %r13, %r9                   # r9 = j0*m
    vmovsd  (%rbx,%r9,8), %xmm4         # load A[j0,k]
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%rsi,%rax,8)
    inc     %rax
    cmp     %rcx, %rax
    jle     .j_scalar
    jmp     .j_done

.j_vec:
    # Vector update for 4 elements
    vmovupd (%rsi,%rax,8), %ymm3        # load C[i, j0:j0+3]
    vpaddq  %ymm6, %ymm5, %ymm8         # indices = [j0*m, (j0+1)*m, ...]
    vgatherdpd (%rbx,%ymm8,8), %ymm4    # gather A[j0:j0+3, k]
    vmulpd  %ymm2, %ymm4, %ymm4         # alpha*A[i,k] * A[j0:j0+3, k]
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rsi,%rax,8)        # store C[i, j0:j0+3]
    add     $4, %rax
    vpaddq  %ymm7, %ymm6, %ymm6         # j0*m += 4*m
    jmp     .j_loop
.j_done:

    inc     %rdx
    jmp     .k_loop
.k_done:

    inc     %rcx
    jmp     .outer_loop
.outer_done:

    # Restore callee-saved registers
    pop     %rbx
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    ret

.size syrk, .-syrk
