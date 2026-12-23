# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D,
#          double *G)
#
# Arguments (SysV x86-64):
# rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
# stack: A, B, F, C, D, G
#
.globl mm3
.text
.type mm3,@function
mm3:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    # save args into stable callee-saved registers
    # rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
    mov     %rdi, %r10        # ni
    mov     %rsi, %r11        # nj
    mov     %rdx, %r12        # nk
    mov     %rcx, %r13        # nl
    mov     %r8,  %r14        # nm
    mov     %r9,  %r15        # E

    # stack args: offset 8=ret addr already consumed by pushes; need original
    # original stack layout at entry (before pushes):
    #   [rsp+8]  A
    #   [rsp+16] B
    #   [rsp+24] F
    #   [rsp+32] C
    #   [rsp+40] D
    #   [rsp+48] G
    # we've pushed 6 regs (48 bytes) after entry, so now offset by +48
    mov     56(%rsp), %rax    # A
    mov     64(%rsp), %rbx    # B
    mov     72(%rsp), %rbp    # F
    mov     80(%rsp), %r9     # C
    # need more regs; use stack slots via local variables on stack
    sub     $48, %rsp
    mov     %rax, 0(%rsp)     # A
    mov     %rbx, 8(%rsp)     # B
    mov     %rbp, 16(%rsp)    # F
    mov     %r9, 24(%rsp)     # C
    mov     88+48(%rsp), %rax # D  (orig off 88, +48 adjust for sub)
    mov     %rax, 32(%rsp)    # D
    mov     96+48(%rsp), %rax # G
    mov     %rax, 40(%rsp)    # G

    # Registers now:
    # r10=ni r11=nj r12=nk r13=nl r14=nm r15=E
    # 0(%rsp)=A 8(%rsp)=B 16(%rsp)=F 24(%rsp)=C 32(%rsp)=D 40(%rsp)=G

    #############################################
    # Loop 1: E[i*nj+j] = sum_k A[i*nk+k]*B[k*nj+j]
    #############################################
    mov     $0, %r9           # i
.L1_i:
    cmp     %r10, %r9
    jge     .L1_done
    mov     $0, %r8           # j
.L1_j:
    cmp     %r11, %r8
    jge     .L1_i_next
    vxorpd  %xmm0, %xmm0, %xmm0
    mov     $0, %rcx          # k
    # E row base: i*nj
    mov     %r9, %rax
    imul    %r11, %rax
    add     %r8, %rax
    lea     (%r15,%rax,8), %rdx  # &E[i*nj+j]
    # A row base: i*nk
    mov     %r9, %rsi
    imul    %r12, %rsi
    mov     0(%rsp), %rdi     # A ptr
    lea     (%rdi,%rsi,8), %rdi  # &A[i*nk]
    mov     8(%rsp), %rbx     # B ptr
    # B col: k*nj + j, start at j
    lea     (%rbx,%r8,8), %rbx    # &B[j] i.e. B[0*nj+j]
.L1_k:
    cmp     %r12, %rcx
    jge     .L1_store
    vmovsd  (%rdi,%rcx,8), %xmm1   # A[i*nk+k]
    # B[k*nj+j] = base + k*nj*8
    mov     %rcx, %rsi
    imul    %r11, %rsi
    vmovsd  (%rbx,%rsi,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    inc     %rcx
    jmp     .L1_k
.L1_store:
    vmovsd  %xmm0, (%rdx)
    inc     %r8
    jmp     .L1_j
.L1_i_next:
    inc     %r9
    jmp     .L1_i
.L1_done:

    #############################################
    # Loop 2: F[i*nl+j] = sum_k C[i*nm+k]*D[k*nl+j]
    #############################################
    mov     $0, %r9           # i  (0..nj)
.L2_i:
    cmp     %r11, %r9
    jge     .L2_done
    mov     $0, %r8           # j (0..nl)
.L2_j:
    cmp     %r13, %r8
    jge     .L2_i_next
    vxorpd  %xmm0, %xmm0, %xmm0
    mov     $0, %rcx          # k
    # F row base: i*nl
    mov     %r9, %rax
    imul    %r13, %rax
    add     %r8, %rax
    mov     16(%rsp), %rdx    # F ptr
    lea     (%rdx,%rax,8), %rdx  # &F[i*nl+j]
    # C row base: i*nm
    mov     %r9, %rsi
    imul    %r14, %rsi
    mov     24(%rsp), %rdi    # C ptr
    lea     (%rdi,%rsi,8), %rdi  # &C[i*nm]
    mov     32(%rsp), %rbx    # D ptr
    lea     (%rbx,%r8,8), %rbx    # &D[j]
.L2_k:
    cmp     %r14, %rcx
    jge     .L2_store
    vmovsd  (%rdi,%rcx,8), %xmm1   # C[i*nm+k]
    mov     %rcx, %rsi
    imul    %r13, %rsi
    vmovsd  (%rbx,%rsi,8), %xmm2    # D[k*nl+j]
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    inc     %rcx
    jmp     .L2_k
.L2_store:
    vmovsd  %xmm0, (%rdx)
    inc     %r8
    jmp     .L2_j
.L2_i_next:
    inc     %r9
    jmp     .L2_i
.L2_done:

    #############################################
    # Loop 3: G[i*nl+j] = sum_k E[i*nj+k]*F[k*nl+j]
    #############################################
    mov     $0, %r9           # i (0..ni)
.L3_i:
    cmp     %r10, %r9
    jge     .L3_done
    mov     $0, %r8           # j (0..nl)
.L3_j:
    cmp     %r13, %r8
    jge     .L3_i_next
    vxorpd  %xmm0, %xmm0, %xmm0
    mov     $0, %rcx          # k
    # G row base: i*nl
    mov     %r9, %rax
    imul    %r13, %rax
    add     %r8, %rax
    mov     40(%rsp), %rdx    # G ptr
    lea     (%rdx,%rax,8), %rdx  # &G[i*nl+j]
    # E row base: i*nj
    mov     %r9, %rsi
    imul    %r11, %rsi
    lea     (%r15,%rsi,8), %rdi  # &E[i*nj]
    mov     16(%rsp), %rbx    # F ptr
    lea     (%rbx,%r8,8), %rbx    # &F[j]
.L3_k:
    cmp     %r11, %rcx
    jge     .L3_store
    vmovsd  (%rdi,%rcx,8), %xmm1   # E[i*nj+k]
    mov     %rcx, %rsi
    imul    %r13, %rsi
    vmovsd  (%rbx,%rsi,8), %xmm2    # F[k*nl+j]
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    inc     %rcx
    jmp     .L3_k
.L3_store:
    vmovsd  %xmm0, (%rdx)
    inc     %r8
    jmp     .L3_j
.L3_i_next:
    inc     %r9
    jmp     .L3_i
.L3_done:

    add     $48, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
.size mm3, .-mm3
