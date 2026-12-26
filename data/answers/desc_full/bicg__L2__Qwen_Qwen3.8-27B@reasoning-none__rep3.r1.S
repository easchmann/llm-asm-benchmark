    .file   "bicg.s"
    .globl  bicg
    .type   bicg, @function

bicg:
    # System V AMD64 ABI:
    # rdi = m (long)
    # rsi = n (long)
    # rdx = A (const double *)
    # rcx = s (double *)
    # r8  = q (double *)
    # r9  = p (const double *)
    # [rsp+8] = r (const double *)
    #
    # Compute: s = A^T * r, q = A * p
    # A is n x m row-major, so A[i][j] = A[i*m + j]
    # s[j] = sum_{i=0}^{n-1} A[i*m+j] * r[i]
    # q[i] = sum_{j=0}^{m-1} A[i*m+j] * p[j]

    # Prologue: save callee-saved registers
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    mov     %rsp, %rbp
    sub     $16, %rsp      # Extra space for alignment and locals

    # Save all arguments to callee-saved registers / local vars
    mov     %rdi, %r12          # r12 = m
    mov     %rsi, %r13          # r13 = n
    mov     %rdx, %r14          # r14 = A
    mov     %rcx, %rbx          # rbx = s
    mov     %r8, %r15           # r15 = q
    mov     %r9, %rax           # rax = p (temp, will save)
    mov     72(%rbp), %rcx      # rcx = r (7th arg, at rbp+56 originally, +16 from sub)
    
    # Actually let me recalculate the stack offset for r.
    # At entry: [rsp+0]=ret, [rsp+8]=r
    # After 6 pushes (48 bytes): rsp = entry_rsp - 48
    # mov %rsp,%rbp: rbp = entry_rsp - 48
    # sub $16,%rsp: rsp = entry_rsp - 64
    # So r is at [entry_rsp + 8] = [rbp + 48 + 8] = [rbp + 56]
    mov     56(%rbp), %rcx      # rcx = r

    # Now: r12=m, r13=n, r14=A, rbx=s, r15=q, rax=p, rcx=r
    # We'll use rdx, rsi, rdi as temp registers (caller-saved)

    # ===== Compute s = A^T * r =====
    # For j = 0..m-1:
    #   acc = 0.0
    #   for i = 0..n-1:
    #     acc += A[i*m + j] * r[i]
    #   s[j] = acc

    xor     %r11, %r11          # r11 = j (outer loop)
.s_loop_j:
    cmp     %r12, %r11
    jge     .s_done
    # j = r11
    xorpd   %xmm0, %xmm0        # acc = 0.0
    xor     %r10, %r10          # r10 = i (inner loop)
.s_loop_i:
    cmp     %r13, %r10
    jge     .s_store
    # Compute address of A[i*m + j]
    mov     %r10, %rdi
    imul    %r12, %rdi          # rdi = i * m
    add     %r11, %rdi          # rdi = i * m + j
    lea     (%r14, %rdi, 8), %rdx   # rdx = &A[i*m + j]
    movsd   (%rdx), %xmm1
    mov     %r10, %rdi
    lea     (%rcx, %rdi, 8), %rsi   # rsi = &r[i]
    movsd   (%rsi), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %r10
    jmp     .s_loop_i
.s_store:
    lea     (%rbx, %r11, 8), %rdi
    movsd   %xmm0, (%rdi)
    inc     %r11
    jmp     .s_loop_j
.s_done:
    # s is computed

    # ===== Compute q = A * p =====
    # For i = 0..n-1:
    #   acc = 0.0
    #   for j = 0..m-1:
    #     acc += A[i*m + j] * p[j]
    #   q[i] = acc

    xor     %r11, %r11          # r11 = i (outer loop)
.q_loop_i:
    cmp     %r13, %r11
    jge     .q_done
    # i = r11
    xorpd   %xmm0, %xmm0        # acc = 0.0
    xor     %r10, %r10          # r10 = j (inner loop)
.q_loop_j:
    cmp     %r12, %r10
    jge     .q_store
    # Compute address of A[i*m + j]
    mov     %r11, %rdi
    imul    %r12, %rdi          # rdi = i * m
    add     %r10, %rdi          # rdi = i * m + j
    lea     (%r14, %rdi, 8), %rdx   # rdx = &A[i*m + j]
    movsd   (%rdx), %xmm1
    mov     %r10, %rdi
    lea     (%rax, %rdi, 8), %rsi   # rsi = &p[j] (rax = p)
    movsd   (%rsi), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %r10
    jmp     .q_loop_j
.q_store:
    lea     (%r15, %r11, 8), %rdi
    movsd   %xmm0, (%rdi)
    inc     %r11
    jmp     .q_loop_i
.q_done:
    # q is computed

    # Epilogue
    add     $16, %rsp
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size bicg, .-bicg
