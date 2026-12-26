.text
.globl atax
.type atax, @function

atax:
    # System V calling convention:
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = x
    # r8  = y
    # r9  = tmp

    mov r10, rdi      # r10 = m (row counter)
    mov r11, rsi      # r11 = n

    # Save pointers in caller-saved registers we can reuse
    mov r12, rcx      # x
    mov r13, r8       # y
    mov r14, r9       # tmp
    mov r15, rdx      # A base

    # Compute n_vec = n & ~3
    mov r11, rsi
    and r11, -4

    # Clear y: y[j] = 0 for j = 0 to n-1
    # r12 = x (saved), r13 = y, r14 = tmp, r15 = A, r10 = m, r11 = n_vec

    # Vector part of clearing y
    xor rdi, rdi      # rdi = column index j
.Lclear_y_vec_loop:
    cmp rdi, r11
    jae .Lclear_y_scalar
    lea rax, [r13 + rdi*8]
    vxorps ymm0, ymm0, ymm0
    vmovups ymm0, [rax]
    add rdi, 4
    jmp .Lclear_y_vec_loop

.Lclear_y_scalar:
    cmp rdi, rsi
    jae .Lclear_y_done
    lea rax, [r13 + rdi*8]
    vxorpd xmm0, xmm0, xmm0
    vmovsd [rax], xmm0
    inc rdi
    jmp .Lclear_y_scalar

.Lclear_y_done:
    # Initialize row loop
    mov rdx, r15      # rdx = current row pointer (A)
    mov r9, r14       # r9 = tmp pointer

.Lrow_loop:
    test r10, r10
    je .Ldone

    # Step a: Dot product s = sum_j A[i][j] * x[j]
    # Use scalar dot product for correctness and simplicity
    # We'll do it in scalar form
    vxorpd xmm0, xmm0, xmm0
    xor rdi, rdi      # j = 0

.Ldot_scalar_loop:
    cmp rdi, rsi
    jae .Ldot_done
    lea rax, [rdx + rdi*8]
    lea rax, [r12 + rdi*8]
    # We need A[i][j] * x[j]
    # A[i][j] is at rdx + rdi*8
    # x[j] is at r12 + rdi*8
    mov rax, rdx
    lea rax, [rax + rdi*8]
    movsd xmm1, [rax]
    mov rax, r12
    lea rax, [rax + rdi*8]
    mulsd xmm1, [rax]
    addsd xmm0, xmm1
    inc rdi
    jmp .Ldot_scalar_loop

.Ldot_done:
    # Store s to tmp[i]
    movsd [r9], xmm0

    # Step c: Update y[j] += A[i][j] * s for all j
    # Broadcast s to all 4 lanes
    movsd xmm1, [r9]
    vbroadcastsd ymm1, xmm1

    # Vector part of y update
    xor rdi, rdi      # j = 0
.Lupdate_vec_loop:
    cmp rdi, r11
    jae .Lupdate_scalar_loop
    lea rax, [rdx + rdi*8]
    lea r16, [r13 + rdi*8]
    vmovups ymm2, [rax]
    vmulps ymm2, ymm2, ymm1
    vmovups ymm3, [r16]
    vaddps ymm3, ymm3, ymm2
    vmovups ymm3, [r16]
    add rdi, 4
    jmp .Lupdate_vec_loop

.Lupdate_scalar_loop:
    cmp rdi, rsi
    jae .Lupdate_done
    lea rax, [rdx + rdi*8]
    movsd xmm2, [rax]
    mulsd xmm2, xmm1
    lea rax, [r13 + rdi*8]
    addsd [rax], xmm2
    inc rdi
    jmp .Lupdate_scalar_loop

.Lupdate_done:
    # Advance pointers
    lea rax, [rsi*8]
    add rdx, rax      # Next row
    add r9, 8         # Next tmp element
    dec r10           # Decrement row counter
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    ret

.size atax, .-atax
