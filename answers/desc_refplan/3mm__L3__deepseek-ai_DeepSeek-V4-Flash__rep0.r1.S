.text
.globl mm3

# void mm3(long ni, long nj, long nk, long nl, long nm,
#         double *E, const double *A, const double *B,
#         double *F, const double *C, const double *D, double *G)

mm3:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    # Save sizes in callee-saved
    movq %rdi, %rbp      # ni
    movq %rsi, %rbx      # nj
    movq %rdx, %r12      # nk
    movq %rcx, %r13      # nl
    movq %r8, %r14       # nm
    movq %r9, %r15       # E

    # Save all pointers on stack (already saved above)
    # Stack after pushes: 56(A),64(B),72(F),80(C),88(D),96(G)

    # ========== 1) E = A*B (ni x nj) ==========
    # Clear E
    movq %r15, %rax
    movq %rbp, %rcx
    imulq %rbx, %rcx
    xorl %r8d, %r8d
.LclrE:
    cmpq %rcx, %r8
    jge .LclrE_done
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rax,%r8,8)
    addq $4, %r8
    jmp .LclrE
.LclrE_done:

    xorl %r9d, %r9d     # row i
.LrowE:
    cmpq %rbp, %r9
    jge .LrowE_done

    # Compute row pointers
    movq %r15, %r13     # E row base
    movq %r9, %rcx
    imulq %rbx, %rcx    # offset = i*nj
    leaq (%r13,%rcx,8), %r13

    movq 8(%rsp), %r14  # A
    movq %r9, %rcx
    imulq %r12, %rcx    # offset = i*nk
    leaq (%r14,%rcx,8), %r14

    xorl %r8d, %r8d     # k
.LkE:
    cmpq %r12, %r8
    jge .LkE_done
    vbroadcastsd (%r14,%r8,8), %ymm0

    # B[k]
    movq 16(%rsp), %rdi
    movq %r8, %rcx
    imulq %rbx, %rcx    # offset = k*nj
    leaq (%rdi,%rcx,8), %rdi

    xorl %r10d, %r10d   # j
.LjE:
    cmpq %rbx, %r10
    jge .LjE_done
    cmpq $3, %r10
    jg .LjE_vec
    # scalar
    vmovsd (%r13,%r10,8), %xmm1
    vmovsd (%rdi,%r10,8), %xmm2
    vfmadd231sd %xmm0, %xmm2, %xmm1
    vmovsd %xmm1, (%r13,%r10,8)
    incq %r10
    jmp .LjE
.LjE_vec:
    vmovupd (%r13,%r10,8), %ymm1
    vmovupd (%rdi,%r10,8), %ymm2
    vfmadd231pd %ymm0, %ymm2, %ymm1
    vmovupd %ymm1, (%r13,%r10,8)
    addq $4, %r10
    jmp .LjE
.LjE_done:
    incq %r8
    jmp .LkE
.LkE_done:
    incq %r9
    jmp .LrowE
.LrowE_done:

    # ========== 2) F = C*D (nj x nl) ==========
    movq 24(%rsp), %rax
    movq %rbx, %rcx
    imulq %r13, %rcx
    xorl %r8d, %r8d
.LclrF:
    cmpq %rcx, %r8
    jge .LclrF_done
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rax,%r8,8)
    addq $4, %r8
    jmp .LclrF
.LclrF_done:

    xorl %r9d, %r9d     # row i
.LrowF:
    cmpq %rbx, %r9
    jge .LrowF_done

    movq 24(%rsp), %r13 # F
    movq %r9, %rcx
    imulq %r13, %rcx    # offset = i*nl
    leaq (%r13,%rcx,8), %r13

    movq 32(%rsp), %r14 # C
    movq %r9, %rcx
    imulq %r14, %rcx    # offset = i*nm
    leaq (%r14,%rcx,8), %r14

    xorl %r8d, %r8d     # k (nm)
.LkF:
    cmpq %r14, %r8
    jge .LkF_done
    vbroadcastsd (%r14,%r8,8), %ymm0

    # D[k]
    movq 40(%rsp), %rdi
    movq %r8, %rcx
    imulq %r13, %rcx    # offset = k*nl
    leaq (%rdi,%rcx,8), %rdi

    xorl %r10d, %r10d   # j (nl)
.LjF:
    cmpq %r13, %r10
    jge .LjF_done
    cmpq $3, %r10
    jg .LjF_vec
    vmovsd (%r13,%r10,8), %xmm1
    vmovsd (%rdi,%r10,8), %xmm2
    vfmadd231sd %xmm0, %xmm2, %xmm1
    vmovsd %xmm1, (%r13,%r10,8)
    incq %r10
    jmp .LjF
.LjF_vec:
    vmovupd (%r13,%r10,8), %ymm1
    vmovupd (%rdi,%r10,8), %ymm2
    vfmadd231pd %ymm0, %ymm2, %ymm1
    vmovupd %ymm1, (%r13,%r10,8)
    addq $4, %r10
    jmp .LjF
.LjF_done:
    incq %r8
    jmp .LkF
.LkF_done:
    incq %r9
    jmp .LrowF
.LrowF_done:

    # ========== 3) G = E*F (ni x nl) ==========
    movq 48(%rsp), %rax
    movq %rbp, %rcx
    imulq %r13, %rcx
    xorl %r8d, %r8d
.LclrG:
    cmpq %rcx, %r8
    jge .LclrG_done
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rax,%r8,8)
    addq $4, %r8
    jmp .LclrG
.LclrG_done:

    xorl %r9d, %r9d     # row i
.LrowG:
    cmpq %rbp, %r9
    jge .LrowG_done

    movq 48(%rsp), %r13 # G
    movq %r9, %rcx
    imulq %r13, %rcx    # offset = i*nl
    leaq (%r13,%rcx,8), %r13

    movq %r15, %r14     # E
    movq %r9, %rcx
    imulq %rbx, %rcx    # offset = i*nj
    leaq (%r14,%rcx,8), %r14

    xorl %r8d, %r8d     # k (nj)
.LkG:
    cmpq %rbx, %r8
    jge .LkG_done
    vbroadcastsd (%r14,%r8,8), %ymm0

    # F[k]
    movq 24(%rsp), %rdi
    movq %r8, %rcx
    imulq %r13, %rcx    # offset = k*nl
    leaq (%rdi,%rcx,8), %rdi

    xorl %r10d, %r10d   # j (nl)
.LjG:
    cmpq %r13, %r10
    jge .LjG_done
    cmpq $3, %r10
    jg .LjG_vec
    vmovsd (%r13,%r10,8), %xmm1
    vmovsd (%rdi,%r10,8), %xmm2
    vfmadd231sd %xmm0, %xmm2, %xmm1
    vmovsd %xmm1, (%r13,%r10,8)
    incq %r10
    jmp .LjG
.LjG_vec:
    vmovupd (%r13,%r10,8), %ymm1
    vmovupd (%rdi,%r10,8), %ymm2
    vfmadd231pd %ymm0, %ymm2, %ymm1
    vmovupd %ymm1, (%r13,%r10,8)
    addq $4, %r10
    jmp .LjG
.LjG_done:
    incq %r8
    jmp .LkG
.LkG_done:
    incq %r9
    jmp .LrowG
.LrowG_done:

    vzeroupper
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size mm3, .-mm3
