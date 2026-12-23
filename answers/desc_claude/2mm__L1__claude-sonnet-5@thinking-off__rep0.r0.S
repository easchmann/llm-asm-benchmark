.text
.globl mm2
.type mm2,@function

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# Incoming registers:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta
#   r8 = tmp, r9 = A
#   stack: [rsp+8]=B, [rsp+16]=C, [rsp+24]=D   (at entry, before any push)

mm2:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    # 6 pushes = 48 bytes. Stack 16-byte aligned at entry (rsp%16==8 before
    # call), so after 48 bytes pushed, rsp%16==8 again (since 48%16==0).
    # We'll account carefully and use sub to align + store doubles.
    sub     $24, %rsp        # 24 bytes: 8 for alpha, 8 for beta, 8 pad -> keeps 16-align
    movsd   %xmm0, 0(%rsp)   # alpha
    movsd   %xmm1, 8(%rsp)   # beta

    # Save loop bounds and matrix pointers into callee-saved registers
    mov     %rdi, %r12       # ni
    mov     %rsi, %r13       # nj
    mov     %rdx, %r14       # nk
    mov     %rcx, %r15       # nl
    mov     %r9,  %rbp       # A

    # Fetch B, C, D from original stack location.
    # Offset from current rsp to original [rsp_entry+8]:
    #   we pushed 48 (6 regs) + 24 (sub) = 72 bytes total extra.
    #   original entry rsp (call-time rsp, pointing at return addr) is now at
    #   current_rsp + 72 + 8(return addr itself was at entry rsp+0, then call
    #   pushed ret addr making entry prologue's rsp = call_rsp - 8)
    #
    # Simplify: right after "push %rbp" (first instruction), rsp_at_that_point
    # = entry_rsp - 8, and [entry_rsp+8] = B, etc. (entry_rsp = rsp value at
    # function entry, which already has return address at entry_rsp+0... )
    #
    # Actually standard fact: at function entry (first instruction), (%rsp) is
    # the return address, and 8(%rsp)=B, 16(%rsp)=C, 24(%rsp)=D (the 7th+ args).
    # We then pushed 48+24=72 bytes. So now:
    #   B is at 72+8 = 80(%rsp)
    #   C is at 72+16 = 88(%rsp)
    #   D is at 72+24 = 96(%rsp)

    mov     80(%rsp), %rbx   # B
    mov     88(%rsp), %r9    # C  (reuse r9, A already saved in rbp)
    mov     96(%rsp), %r10   # D

    # r8 = tmp (untouched since entry)
    # rbp = A
    # rbx = B
    # r9  = C
    # r10 = D
    # r12 = ni, r13 = nj, r14 = nk, r15 = nl

    movsd   0(%rsp), %xmm8   # alpha persistent
    movsd   8(%rsp), %xmm9   # beta persistent

    # ---------------- Phase 1: tmp = alpha * (A * B) ----------------
    xor     %r11, %r11        # i = 0
p1_i:
    cmp     %r12, %r11
    jge     p1_i_done

    # A row base pointer: rbp + i*nk*8
    mov     %r11, %rax
    imul    %r14, %rax
    lea     (%rbp, %rax, 8), %rax   # A_row
    push    %rax                    # save A_row on stack temporarily (slot A)

    xor     %rcx, %rcx        # j = 0
p1_j:
    cmp     %r13, %rcx
    jge     p1_j_done

    vxorpd  %xmm2, %xmm2, %xmm2   # sum = 0
    xor     %rdx, %rdx            # k = 0
    mov     (%rsp), %rax           # A_row
p1_k:
    cmp     %r14, %rdx
    jge     p1_k_done

    movsd   (%rax, %rdx, 8), %xmm3   # A_row[k]

    mov     %rdx, %rsi
    imul    %r13, %rsi
    add     %rcx, %rsi
    movsd   (%rbx, %rsi, 8), %xmm4   # B[k*nj+j]

    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    inc     %rdx
    jmp     p1_k

p1_k_done:
    mulsd   %xmm8, %xmm2

    mov     %r11, %rsi
    imul    %r13, %rsi
    add     %rcx, %rsi
    movsd   %xmm2, (%r8, %rsi, 8)    # tmp[i*nj+j] = alpha*sum

    inc     %rcx
    jmp     p1_j

p1_j_done:
    add     $8, %rsp           # pop A_row slot
    inc     %r11
    jmp     p1_i

p1_i_done:

    # ---------------- Phase 2: D = beta*D + tmp * C ----------------
    xor     %r11, %r11        # i = 0
p2_i:
    cmp     %r12, %r11
    jge     p2_i_done

    # tmp row base: r8 + i*nj*8
    mov     %r11, %rax
    imul    %r13, %rax
    lea     (%r8, %rax, 8), %rax     # tmp_row
    push    %rax

    xor     %rcx, %rcx        # j = 0 (column of D / C)
p2_j:
    cmp     %r15, %rcx
    jge     p2_j_done

    vxorpd  %xmm2, %xmm2, %xmm2   # sum = 0
    xor     %rdx, %rdx            # k = 0
    mov     (%rsp), %rax            # tmp_row

p2_k:
    cmp     %r13, %rdx
    jge     p2_k_done

    movsd   (%rax, %rdx, 8), %xmm3   # tmp_row[k]

    mov     %rdx, %rsi
    imul    %r15, %rsi
    add     %rcx, %rsi
    movsd   (%r9, %rsi, 8), %xmm4    # C[k*nl+j]

    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    inc     %rdx
    jmp     p2_k

p2_k_done:
    # D index = i*nl + j
    mov     %r11, %rsi
    imul    %r15, %rsi
    add     %rcx, %rsi

    movsd   (%r10, %rsi, 8), %xmm5   # D[i][j]
    mulsd   %xmm9, %xmm5             # beta * D
    addsd   %xmm2, %xmm5             # + sum
    movsd   %xmm5, (%r10, %rsi, 8)

    inc     %rcx
    jmp     p2_j

p2_j_done:
    add     $8, %rsp
    inc     %r11
    jmp     p2_i

p2_i_done:

    add     $24, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size mm2, .-mm2
