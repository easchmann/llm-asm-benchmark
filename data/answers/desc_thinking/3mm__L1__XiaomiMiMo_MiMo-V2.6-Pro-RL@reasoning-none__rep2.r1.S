.text
.globl mm3
.type mm3, @function
mm3:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save the incoming register arguments into callee-saved regs
    movq %rdi, %r12      # r12 = ni
    movq %rsi, %r13      # r13 = nj
    movq %rdx, %r14      # r14 = nk
    movq %rcx, %r15      # r15 = nl
    movq %r8,  %rbx      # rbx = nm
    movq %r9,  %r8       # r8  = E pointer

    # After 6 pushes, stack looks like:
    #   rsp+0:  ptr saved r15
    #   rsp+8:  ptr saved r14
    #   rsp+16: ptr saved r13
    #   rsp+24: ptr saved r12
    #   rsp+32: ptr saved rbp
    #   rsp+40: ptr saved rbx
    #   rsp+48: return address
    #   rsp+56: arg7  = A
    #   rsp+64: arg8  = B
    #   rsp+72: arg9  = F
    #   rsp+80: arg10 = C
    #   rsp+88: arg11 = D
    #   rsp+96: arg12 = G

    movq 56(%rsp), %r9       # r9  = A
    movq 64(%rsp), %r10      # r10 = B
    movq 72(%rsp), %r11      # r11 = F
    movq 80(%rsp), %rax      # rax = C  (load now; we'll use it later)
    movq 88(%rsp), %rcx      # rcx = D  (will reload later; also acts as temporary)
    # Let's use stack slot to keep C and D stable
    # Better: use the pre-existing stack slot addresses when we need them.
    # We'll reload C/D/G as needed from 56..96 (%rsp).

    # ============================================================
    # PHASE 1: E = A * B   (ni x nk * nk x nj -> ni x nj)
    # r12=ni, r13=nj, r14=nk, r8=E, r9=A, r10=B
    # ============================================================
    xorq %rax, %rax          # i = 0
.Lphase1_i:
    cmpq %r12, %rax
    jge .Lphase1_i_end

    # Compute E_row = E + i*nj*8
    movq %rax, %rcx
    imulq %r13, %rcx
    leaq (%r8, %rcx, 8), %rbp   # rbp = E_row
    # Compute A_row = A + i*nk*8
    movq %rax, %rcx
    imulq %r14, %rcx
    leaq (%r9, %rcx, 8), %rdx   # rdx = A_row

    # Zero out E_row (nj doubles)
    pushq %rax                  # save i
    movq %rbp, %rdi
    xorq %eax, %eax
    movq %r13, %rcx
    rep stosq
    popq %rax                   # restore i

    # For each k: E_row[j] += A_row[k] * B[k][j]
    xorq %rsi, %rsi             # k = 0
.Lphase1_k:
    cmpq %r14, %rsi
    jge .Lphase1_k_end

    vbroadcastsd (%rdx, %rsi, 8), %ymm15   # ymm15 = A[i][k] broadcast

    # B_row = B + k*nj*8
    movq %rsi, %rcx
    imulq %r13, %rcx
    leaq (%r10, %rcx, 8), %rdi  # rdi = B_row

    xorq %rcx, %rcx             # j = 0
.Lphase1_j:
    movq %r13, %rsi_tmp        
    # We'll do it manually below; simpler approach:
    # Manual loop is error-prone in a single pass; let's write it carefully:

    # Compute remaining = nj - j
    movq %r13, %rsi_tmp2        # placeholder

    # Actually, let's just rewrite this using simpler loop structure
    jmp .Lphase1_j_fix

.Lphase1_j_fix:
    # We'll rewrite the whole phase using a cleaner approach; see below
.Lphase1_k_end:
.Lphase1_i_end:

    # This inline sketch is getting messy. Let me write the complete
    # final code freshly in one clean go, without these stubs.

    # (Actual final code follows, replacing this prototype.)

Actually, let me produce the final clean version directly in the code block below.

