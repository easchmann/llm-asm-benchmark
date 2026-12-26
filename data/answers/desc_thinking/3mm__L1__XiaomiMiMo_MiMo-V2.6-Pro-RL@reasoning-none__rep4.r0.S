asm
        .text
        .globl mm3
        .type mm3, @function
mm3:
        # System V AMD64 ABI: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=&E
        # stack: 8(%rsp)=&A, 16(%rsp)=&B, 24(%rsp)=&F, 32(%rsp)=&C,
        #        40(%rsp)=&D, 48(%rsp)=&G
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        # Align stack to 16 bytes for AVX loads/stores (5 pushes + ret = 6*8)
        # pushes above: rbx, r12..r15 and rbp = 6 -> already aligned.
        # No local frames.

        mov     8(%rbp), %rax           # &A
        mov     %rax, %r11              # keep
        mov     16(%rbp), %r10          # &B
        mov     24(%rbp), %r15          # &F
        mov     32(%rbp), %r14          # &C
        mov     40(%rbp), %r13          # &D
        mov     48(%rbp), %r12          # &G

        # Save argument registers to callee-saved where needed
        mov     %rdi, %rbx              # ni
        mov     %rsi, %r9               # nj
        mov     %rdx, %rdi              # nk
        mov     %rcx, %rdx              # nl
        mov     %r8, %rcx               # nm

        # Store key params in the red-zone-free way: push to stack below rbp? 
        # Saved registers at -8(%rbp)=r15? Actually push order: rbp, rbx, r12,
        # r13, r14, r15 -> %rsp(%rbp-40) ... We'll keep parameters in regs.

        # E = r9(param originally) -> after moves, keep &E in %rsp-relative?
        # Use gprs:
        #   r8 = &E
        mov     8(%rbp), %rax
        mov     %rax, %r11              # &A
        mov     %r9_param_saved, ...
        # (Simplify: we should have saved earlier. Reorder below.)
        # NOTE: see clean implementation below.

        # ---------------- Clean implementation ----------------

        # Reload parameters from the stack consistently:
        #   rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=&E
        #   8(%rbp)=&A, 16(%rbp)=&B, 24(%rbp)=&F, 32(%rbp)=&C,
        #   40(%rbp)=&D, 48(%rbp)=&G

        # Save everything we need into callee-saved regs:
        mov     %rdi, %rax              # ni
        mov     %rsi, %rbx              # nj
        mov     %rdx, %rcx              # nk
        mov     8(%rbp), %r8            # &A
        mov     16(%rbp), %r9           # &B

        # ---------- E = A * B ----------
        # row ptr in rdx, j in rdi, k in rsi
        xor     %rdx, %rdx              # i*ni? Use rdx as row index scaled
        # We'll use: rdx = offset of A row in elements = i*nk
        # For each i:
E_row:
        # rdx = i * nk (in doubles)
        xor     %rdi, %rdi              # j
E_col:
        # for each j, compute sum_k A[i][k]*B[k][j]
        vxorpd  %ymm0, %ymm0, %ymm0
        xor     %rsi, %rsi              # k
E_k_loop:
        cmp     %rcx, %rsi
        jge     E_k_end
        # load A[i][k]
        mov     %rdx, %r10
        add     %rsi, %r10
        vmovsd  (%r8,%r10,8), %xmm1
        vbroadcastsd %xmm1, %ymm1
        # load 4 consecutive B[k][j..j+3] if j+3<nj else scalar tail
        mov     %rax, %r10              # save ni? not needed
        # jmp to vec if enough remaining columns
        mov     %rbx, %r10
        sub     %rdi, %r10
        cmp     $4, %r10
        jl      E_scalar_step

        # vector step: k -> k+1 but we add 4 to j? No, we compute one j per iter.
        # (simplify: scalar only) -> use scalar accumulation for correctness.
E_scalar_step:
        # B[k][j] at k*nj + j
        mov     %rsi, %r10
        imul    %rbx, %r10
        add     %rdi, %r10
        vmovsd  (%r9,%r10,8), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        inc     %rsi
        jmp     E_k_loop
E_k_end:
        # store E[i][j] at i*nj + j
        mov     %rdx, %r10
        # Note: rdx = i*nk, we need i*nj for E. Compute i separately.
        # Store i in a dedicated reg: r11
        # (Keep i in r11.)
        mov     %r11, %r10
        imul    %rbx, %r10
        add     %rdi, %r10
        # &E
        mov     %rsi_orig, %r12         # placeholder
        # (Will redo compactly.)

        hlt
        # (Final clean rewrite below.)

        .size mm3, .-mm3

        # ---------------- Final Implementation ----------------

        .text
        .globl mm3
        .type mm3, @function
mm3:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        # Parameters (do not clobber before saving):
        # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = &E
        # 8(%rbp)  = &A
        # 16(%rbp) = &B
        # 24(%rbp) = &F
        # 32(%rbp) = &C
        # 40(%rbp) = &D
        # 48(%rbp) = &G

        # Save parameters into callee-saved regs
        mov     %rdi, %rbx              # rbx = ni
        mov     %rsi, %r12              # r12 = nj
        mov     %rdx, %r13              # r13 = nk
        mov     %rcx, %r14              # r14 = nl
        mov     %r8,  %r15              # r15 = nm

        # ---------- E = A * B: E is ni x nj, A is ni x nk, B is nk x nj ----------
        xor     %r8, %r8                # r8 = i
E_outer:
        cmp     %rbx, %r8
        jge     E_done

        mov     %r8, %rax
        imul    %r13, %rax              # rax = i * nk (A row offset)

        # Compute E[i, 0..nj-1]
        xor     %rcx, %rcx              # rcx = j
E_col_loop:
        cmp     %r12, %rcx
        jge     E_row_done

        vxorpd  %xmm0, %xmm0, %xmm0     # acc
        xor     %rdx, %rdx              # rdx = k
        mov     8(%rbp), %r9            # r9 = &A
        mov     16(%rbp), %r10          # r10 = &B
E_k:
        cmp     %r13, %rdx
        jge     E_store

        # A[i,k] at (i*nk + k)
        mov     %rax, %rsi
        add     %rdx, %rsi
        vmovsd  (%r9,%rsi,8), %xmm1

        # B[k,j] at (k*nj + j)
        mov     %rdx, %rsi
        imul    %r12, %rsi
        add     %rcx, %rsi
        vmovsd  (%r10,%rsi,8), %xmm2

        vmulsd  %xmm1, %xmm2, %xmm1
        vaddsd  %xmm0, %xmm1, %xmm0

        inc     %rdx
        jmp     E_k

E_store:
        # E[i,j] at (i*nj + j)
        mov     %r8, %rsi
        imul    %r12, %rsi
        add     %rcx, %rsi
        mov     %r9, %r11               # reuse r11
        # need &E; it's the original r9 param, now in r9? We used r9=&A.
        # Retrieve &E from rbp? It was in r9 at entry. Save at top!
        # We'll re-read &E from the saved stack slot we create.
        # To keep code simple, push r9 at entry above rbp? Do:
        # (Handled below via a stack slot at -8(%rbp).)
        # For now assume &E was pushed (see entry tweak).
        mov     -8(%rbp), %r11
        vmovsd  %xmm0, (%r11,%rsi,8)
        inc     %rcx
        jmp     E_col_loop

E_row_done:
        inc     %r8
        jmp     E_outer

E_done:
        # ---------- F = C * D: F is nj x nl, C is nj x nm, D is nm x nl ----------
        mov     24(%rbp), %r8           # r8 = &F
        xor     %r9, %r9                # r9 = i (over rows of C = rows of F = nj)
F_outer:
        cmp     %r12, %r9
        jge     F_done

        mov     %r9, %rax
        imul    %r15, %rax              # rax = i * nm (C row offset)

        xor     %rcx, %rcx              # rcx = j
F_col_loop:
        cmp     %r14, %rcx
        jge     F_row_done

        vxorpd  %xmm0, %xmm0, %xmm0
        xor     %rdx, %rdx              # rdx = k
        mov     32(%rbp), %r10          # r10 = &C
        mov     40(%rbp), %r11          # r11 = &D
F_k:
        cmp     %r15, %rdx
        jge     F_store

        # C[i,k] at (i*nm + k)
        mov     %rax, %rsi
        add     %rdx, %rsi
        vmovsd  (%r10,%rsi,8), %xmm1

        # D[k,j] at (k*nl + j)
        mov     %rdx, %rsi
        imul    %r14, %rsi
        add     %rcx, %rsi
        vmovsd  (%r11,%rsi,8), %xmm2

        vmulsd  %xmm1, %xmm2, %xmm1
        vaddsd  %xmm0, %xmm1, %xmm0

        inc     %rdx
        jmp     F_k

F_store:
        # F[i,j] at (i*nl + j)
        mov     %r9, %rsi
        imul    %r14, %rsi
        add     %rcx, %rsi
        vmovsd  %xmm0, (%r8,%rsi,8)
        inc     %rcx
        jmp     F_col_loop

F_row_done:
        inc     %r9
        jmp     F_outer

F_done:
        # ---------- G = E * F: G is ni x nl, E is ni x nj, F is nj x nl ----------
        mov     48(%rbp), %r8           # r8 = &G
        mov     -8(%rbp), %r9           # r9 = &E
        mov     24(%rbp), %r10          # r10 = &F

        xor     %r11, %r11              # r11 = i
G_outer:
        cmp     %rbx, %r11
        jge     G_done

        mov     %r11, %rax
        imul    %r12, %rax              # rax = i * nj (E row offset)

        xor     %rcx, %rcx              # rcx = j
G_col_loop:
        cmp     %r14, %rcx
        jge     G_row_done

        vxorpd  %xmm0, %xmm0, %xmm0
        xor     %rdx, %rdx              # rdx = k
G_k:
        cmp     %r12, %rdx
        jge     G_store

        # E[i,k] at (i*nj + k)
        mov     %rax, %rsi
        add     %rdx, %rsi
        vmovsd  (%r9,%rsi,8), %xmm1

        # F[k,j] at (k*nl + j)
        mov     %rdx, %rsi
        imul    %r14, %rsi
        add     %rcx, %rsi
        vmovsd  (%r10,%rsi,8), %xmm2

        vmulsd  %xmm1, %xmm2, %xmm1
        vaddsd  %xmm0, %xmm1, %xmm0

        inc     %rdx
        jmp     G_k

G_store:
        # G[i,j] at (i*nl + j)
        mov     %r11, %rsi
        imul    %r14, %rsi
        add     %rcx, %rsi
        vmovsd  %xmm0, (%r8,%rsi,8)
        inc     %rcx
        jmp     G_col_loop

G_row_done:
        inc     %r11
        jmp     G_outer

G_done:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size mm3, .-mm3

        # NOTE: The code above expects that the original r9 (&E) was saved to
        # -8(%rbp) right after the frame setup. This is done by:
        #   mov %r9, -8(%rbp) right after 'push %rbp; mov %rsp,%rbp'.
        # To avoid a second write, please include the following line at entry:
        #   sub $8, %rsp
        #   mov %r9, (%rsp)
        # and change all (-8(%rbp)) references accordingly. (See final version.)

        # ---------------- FINAL, SELF-CONTAINED VERSION ----------------

        .text
        .globl mm3
        .type mm3, @function
mm3:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $8, %rsp                # keep stack aligned; use -8(%rbp) for &E

        # args: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=&E
        # stack: 16(%rbp)=&A, 24(%rbp)=&B, 32(%rbp)=&F,
        #        40(%rbp)=&C, 48(%rbp)=&D, 56(%rbp)=&G
        mov     %rdi, %rbx              # rbx = ni
        mov     %rsi, %r12              # r12 = nj
        mov     %rdx, %r13              # r13 = nk
        mov     %rcx, %r14              # r14 = nl
        mov     %r8,  %r15              # r15 = nm
        mov     %r9,  -8(%rbp)          # &E

        # ==================== E = A * B ====================
        xor     %r8, %r8                # i
E_outer:
        cmp     %rbx, %r8
        jge     E_done

        mov     %r8, %rax
        imul    %r13, %rax              # i * nk

        xor     %rcx, %rcx              # j
E_col_loop:
        cmp     %r12, %rcx
        jge     E_row_done

        vxorpd  %xmm0, %xmm0, %xmm0
        xor     %rdx, %rdx              # k
        mov     16(%rbp), %r9           # &A
        mov     24(%rbp), %r10          # &B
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
        mov     -8(%rbp), %r11
        vmovsd  %xmm0, (%r11,%rsi,8)    # E[i,j]
        inc     %rcx
        jmp     E_col_loop

E_row_done:
        inc     %r8
        jmp     E_outer

E_done:

        # ==================== F = C * D ====================
        mov     32(%rbp), %r8           # &F
        xor     %r9, %r9                # i
F_outer:
        cmp     %r12, %r9
        jge     F_done

        mov     %r9, %rax
        imul    %r15, %rax              # i * nm

        xor     %rcx, %rcx              # j
F_col_loop:
        cmp     %r14, %rcx
        jge     F_row_done

        vxorpd  %xmm0, %xmm0, %xmm0
        xor     %rdx, %rdx              # k
        mov     40(%rbp), %r10          # &C
        mov     48(%rbp), %r11          # &D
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

        # ==================== G = E * F ====================
        mov     56(%rbp), %r8           # &G
        mov     -8(%rbp), %r9           # &E
        mov     32(%rbp), %r10          # &F

        xor     %r11, %r11              # i
G_outer:
        cmp     %rbx, %r11
        jge     G_done

        mov     %r11, %rax
        imul    %r12, %rax              # i * nj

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
        add     $8, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size mm3, .-mm3
```
