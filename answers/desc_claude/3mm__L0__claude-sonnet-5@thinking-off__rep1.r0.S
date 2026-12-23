.text
.globl mm3
.type mm3,@function

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B, double *F,
#          const double *C, const double *D, double *G)
#
# Args (SysV):
# rdi = ni
# rsi = nj
# rdx = nk
# rcx = nl
# r8  = nm
# r9  = E
# [rsp+8]  = A
# [rsp+16] = B
# [rsp+24] = F
# [rsp+32] = C
# [rsp+40] = D
# [rsp+48] = G

mm3:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    # save args in callee-saved regs since we need many
    # stack after pushes: return address at rsp+48+... let's compute offsets
    # 6 pushes = 48 bytes, so original stack args are now at rsp+48+8*n
    # original [rsp+8] (A) before pushes -> now [rsp+8+48] = [rsp+56]
    # original [rsp+16] (B) -> [rsp+64]
    # original [rsp+24] (F) -> [rsp+72]
    # original [rsp+32] (C) -> [rsp+80]
    # original [rsp+40] (D) -> [rsp+88]
    # original [rsp+48] (G) -> [rsp+96]

    mov %rdi, %r10      # ni
    mov %rsi, %r11      # nj
    mov %rdx, %r12      # nk
    mov %rcx, %r13      # nl
    mov %r8,  %r14      # nm
    mov %r9,  %r15      # E

    mov 56(%rsp), %rax  # A
    mov 64(%rsp), %rbx  # B
    mov 72(%rsp), %rbp  # F
    mov 80(%rsp), %r8   # C  (r8 free now)
    mov 88(%rsp), %r9   # D
    # G stays to be loaded later from stack at the right time

    # Need more registers; push these computed values onto stack area for later use
    # We'll use: r10=ni, r11=nj, r12=nk, r13=nl, r14=nm, r15=E, rax=A, rbx=B, rbp=F, r8=C, r9=D
    # G will be loaded as needed via stack offset 96(%rsp) (still valid, we haven't pushed more)

    #############################################
    # Phase 1: E[ni x nj] = A[ni x nk] * B[nk x nj]
    #############################################
    xor %rcx, %rcx          # i = 0
.p1_i_loop:
    cmp %r10, %rcx
    jge .p1_i_done

    xor %rdx, %rdx          # j = 0
.p1_j_loop:
    cmp %r11, %rdx
    jge .p1_j_done

    vxorpd %xmm0, %xmm0, %xmm0   # acc = 0.0
    xor %rsi, %rsi               # k = 0

    # compute base addresses:
    # A row i: A + i*nk*8
    # B elem (k,j): B + (k*nj+j)*8
.p1_k_loop:
    cmp %r12, %rsi
    jge .p1_k_done

    mov %rcx, %rdi
    imul %r12, %rdi          # i*nk
    add %rsi, %rdi           # i*nk + k
    vmovsd (%rax,%rdi,8), %xmm1   # A[i*nk+k]

    mov %rsi, %rdi
    imul %r11, %rdi          # k*nj
    add %rdx, %rdi           # k*nj + j
    vmovsd (%rbx,%rdi,8), %xmm2   # B[k*nj+j]

    vfmadd231sd %xmm2, %xmm1, %xmm0

    inc %rsi
    jmp .p1_k_loop
.p1_k_done:

    mov %rcx, %rdi
    imul %r11, %rdi
    add %rdx, %rdi
    vmovsd %xmm0, (%r15,%rdi,8)   # E[i*nj+j]

    inc %rdx
    jmp .p1_j_loop
.p1_j_done:

    inc %rcx
    jmp .p1_i_loop
.p1_i_done:

    #############################################
    # Phase 2: F[nj x nl] = C[nj x nm] * D[nm x nl]
    #############################################
    xor %rcx, %rcx          # i = 0
.p2_i_loop:
    cmp %r11, %rcx
    jge .p2_i_done

    xor %rdx, %rdx          # j = 0
.p2_j_loop:
    cmp %r13, %rdx
    jge .p2_j_done

    vxorpd %xmm0, %xmm0, %xmm0
    xor %rsi, %rsi               # k = 0

.p2_k_loop:
    cmp %r14, %rsi
    jge .p2_k_done

    mov %rcx, %rdi
    imul %r14, %rdi          # i*nm
    add %rsi, %rdi           # i*nm + k
    vmovsd (%r8,%rdi,8), %xmm1   # C[i*nm+k]

    mov %rsi, %rdi
    imul %r13, %rdi          # k*nl
    add %rdx, %rdi           # k*nl + j
    vmovsd (%r9,%rdi,8), %xmm2   # D[k*nl+j]

    vfmadd231sd %xmm2, %xmm1, %xmm0

    inc %rsi
    jmp .p2_k_loop
.p2_k_done:

    mov %rcx, %rdi
    imul %r13, %rdi
    add %rdx, %rdi
    vmovsd %xmm0, (%rbp,%rdi,8)   # F[i*nl+j]

    inc %rdx
    jmp .p2_j_loop
.p2_j_done:

    inc %rcx
    jmp .p2_i_loop
.p2_i_done:

    #############################################
    # Phase 3: G[ni x nl] = E[ni x nj] * F[nj x nl]
    #############################################
    mov 96(%rsp), %r8       # G

    xor %rcx, %rcx          # i = 0
.p3_i_loop:
    cmp %r10, %rcx
    jge .p3_i_done

    xor %rdx, %rdx          # j = 0
.p3_j_loop:
    cmp %r13, %rdx
    jge .p3_j_done

    vxorpd %xmm0, %xmm0, %xmm0
    xor %rsi, %rsi               # k = 0

.p3_k_loop:
    cmp %r11, %rsi
    jge .p3_k_done

    mov %rcx, %rdi
    imul %r11, %rdi          # i*nj
    add %rsi, %rdi           # i*nj + k
    vmovsd (%r15,%rdi,8), %xmm1   # E[i*nj+k]

    mov %rsi, %rdi
    imul %r13, %rdi          # k*nl
    add %rdx, %rdi           # k*nl + j
    vmovsd (%rbp,%rdi,8), %xmm2   # F[k*nl+j]

    vfmadd231sd %xmm2, %xmm1, %xmm0

    inc %rsi
    jmp .p3_k_loop
.p3_k_done:

    mov %rcx, %rdi
    imul %r13, %rdi
    add %rdx, %rdi
    vmovsd %xmm0, (%r8,%rdi,8)   # G[i*nl+j]

    inc %rdx
    jmp .p3_j_loop
.p3_j_done:

    inc %rcx
    jmp .p3_i_loop
.p3_i_done:

    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size mm3, .-mm3
