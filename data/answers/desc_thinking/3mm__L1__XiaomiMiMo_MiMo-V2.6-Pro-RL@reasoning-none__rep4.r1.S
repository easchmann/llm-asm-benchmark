        .text
        .globl mm3
        .type mm3, @function
mm3:
        # System V AMD64 ABI:
        #   rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=&E
        #   stack args: 8(%rsp)=&A, 16(%rsp)=&B, 24(%rsp)=&F,
        #               32(%rsp)=&C, 40(%rsp)=&D, 48(%rsp)=&G

        # Build frame: push callee-saved regs and stash &E and stack args
        # so we have a stable home for everything.
        sub     $64, %rsp               # 8 slots; keeps 16-byte alignment
                                        # (ret addr + 64 = 72 => aligned)

        # Save callee-saved registers (we'll restore at end)
        mov     %rbx, 48(%rsp)          # scratch slots
        mov     %rbp, 40(%rsp)
        mov     %r12, 32(%rsp)
        mov     %r13, 24(%rsp)
        mov     %r14, 16(%rsp)
        mov     %r15,  8(%rsp)

        # Locals layout on rsp (after sub $64):
        #   0(%rsp)   = &E          (saved from r9)
        #   8(%rsp)   = saved r15
        #   16(%rsp)  = saved r14
        #   24(%rsp)  = saved r13
        #   32(%rsp)  = saved r12
        #   40(%rsp)  = saved rbp
        #   48(%rsp)  = saved rbx
        #   56(%rsp)  = scratch
        mov     %r9, (%rsp)             # &E

        # After the sub, the stack arguments moved up by 64:
        #   original  8(%rsp) [pre-sub] = &A  ->  now at 72(%rsp)
        #   original 16(%rsp)           = &B  ->  now at 80(%rsp)
        #   original 24(%rsp)           = &F  ->  now at 88(%rsp)
        #   original 32(%rsp)           = &C  ->  now at 96(%rsp)
        #   original 40(%rsp)           = &D  ->  now at 104(%rsp)
        #   original 48(%rsp)           = &G  ->  now at 112(%rsp)

        # Copy all args into callee-saved / known locations
        mov     %rdi, %rbx              # rbx = ni
        mov     %rsi, %r12              # r12 = nj
        mov     %rdx, %r13              # r13 = nk
        mov     %rcx, %r14              # r14 = nl
        mov     %r8,  %r15              # r15 = nm

        # =============== E = A * B ===============
        xor     %r8, %r8                # i
E_outer:
        cmp     %rbx, %r8
        jge     E_done

        mov     %r8, %rax
        imul    %r13, %rax              # rax = i*nk

        xor     %rcx, %rcx              # j
E_col_loop:
        cmp     %r12, %rcx
        jge     E_row_done

        vxorpd  %xmm0, %xmm0, %xmm0
        xor     %rdx, %rdx              # k
        mov     72(%rsp), %r9           # &A
        mov     80(%rsp), %r10          # &B
E_k:
        cmp     %r13, %rdx
        jge     E_store

        mov     %rax, %rsi
        add     %rdx, %rsi
        vmovsd  (%r9,%rsi,8), %xmm1     # A[i,k]

        mov     %rdx, %rsi
        imul    %r12, %rsi
        add     %rcx, %rsi
        vmovsd  (%r10,%rsi,8), %xmm2    # B[k,j]

        vmulsd  %xmm1, %xmm2, %xmm1
        vaddsd  %xmm0, %xmm1, %xmm0

        inc     %rdx
        jmp     E_k

E_store:
        mov     %r8, %rsi
        imul    %r12, %rsi
        add     %rcx, %rsi
        mov     (%rsp), %r11            # &E
        vmovsd  %xmm0, (%r11,%rsi,8)    # E[i,j]
        inc     %rcx
        jmp     E_col_loop

E_row_done:
        inc     %r8
        jmp     E_outer

E_done:

        # =============== F = C * D ===============
        mov     88(%rsp), %r8           # &F
        xor     %r9, %r9                # i
F_outer:
        cmp     %r12, %r9
        jge     F_done

        mov     %r9, %rax
        imul    %r15, %rax              # i*nm

        xor     %rcx, %rcx              # j
F_col_loop:
        cmp     %r14, %rcx
        jge     F_row_done

        vxorpd  %xmm0, %xmm0, %xmm0
        xor     %rdx, %rdx              # k
        mov     96(%rsp), %r10          # &C
        mov     104(%rsp), %r11         # &D
F_k:
        cmp     %r15, %rdx
        jge     F_store

        mov     %rax, %rsi
        add     %rdx, %rsi
        vmovsd  (%r10,%rsi,8), %xmm1    # C[i,k]

        mov     %rdx, %rsi
        imul    %r14, %rsi
        add     %rcx, %rsi
        vmovsd  (%r11,%rsi,8), %xmm2    # D[k,j]

        vmulsd  %xmm1, %xmm2, %xmm1
        vaddsd  %xmm0, %xmm1, %xmm0

        inc     %rdx
        jmp     F_k

F_store:
        mov     %r9, %rsi
        imul    %r14, %rsi
        add     %rcx, %rsi
        vmovsd  %xmm0, (%r8,%rsi,8)     # F[i,j]
        inc     %rcx
        jmp     F_col_loop

F_row_done:
        inc     %r9
        jmp     F_outer

F_done:

        # =============== G = E * F ===============
        mov     112(%rsp), %r8          # &G
        mov     (%rsp), %r9             # &E
        mov     88(%rsp), %r10          # &F

        xor     %r11, %r11              # i
G_outer:
        cmp     %rbx, %r11
        jge     G_done

        mov     %r11, %rax
        imul    %r12, %rax              # i*nj

        xor     %rcx, %rcx              # j
G_col_loop:
        cmp     %r14, %rcx
        jge     G_row_done

        vxorpd  %xmm0, %xmm0, %xmm0
        xor     %rdx, %rdx              # k
G_k:
        cmp     %r12, %rdx
        jge     G_store

        mov     %rax, %rsi
        add     %rdx, %rsi
        vmovsd  (%r9,%rsi,8), %xmm1     # E[i,k]

        mov     %rdx, %rsi
        imul    %r14, %rsi
        add     %rcx, %rsi
        vmovsd  (%r10,%rsi,8), %xmm2    # F[k,j]

        vmulsd  %xmm1, %xmm2, %xmm1
        vaddsd  %xmm0, %xmm1, %xmm0

        inc     %rdx
        jmp     G_k

G_store:
        mov     %r11, %rsi
        imul    %r14, %rsi
        add     %rcx, %rsi
        vmovsd  %xmm0, (%r8,%rsi,8)     # G[i,j]
        inc     %rcx
        jmp     G_col_loop

G_row_done:
        inc     %r11
        jmp     G_outer

G_done:
        # Restore callee-saved regs and stack
        mov     48(%rsp), %rbx
        mov     40(%rsp), %rbp
        mov     32(%rsp), %r12
        mov     24(%rsp), %r13
        mov     16(%rsp), %r14
        mov      8(%rsp), %r15
        add     $64, %rsp
        ret

        .size mm3, .-mm3
