.text
.globl gemver
.type gemver, @function

gemver:
    // Args: rdi=n, xmm0=alpha, xmm1=beta
    //       rdx=A, rcx=u1, r8=v1, r9=u2
    //       [rsp+0]=v2, [rsp+8]=w, [rsp+16]=x, [rsp+24]=y, [rsp+32]=z

    mov r10, [rsp+0]    // v2
    mov r11, [rsp+8]    // w
    mov rbx, [rsp+16]   // x
    mov r12, [rsp+24]   // y
    mov r13, [rsp+32]   // z

    push rbp
    push rsi
    push r14
    push r15
    push rax

    mov r15, rdi        // r15 = n

    // ============================================================
    // STEP 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    // ============================================================
    xor r14, r14
    mov rax, rdx

.s1_outer:
    vbroadcastsd ymm2, [rcx + r14*8]
    vbroadcastsd ymm3, [r9 + r14*8]

    mov rdi, r15
    mov eax, edi
    and eax, -4
    shrl eax, 2
    xor rsi, rsi

    test eax, eax
    jz .s1_scalar

.s1_vec:
    vmovupd ymm4, [r8 + rsi]
    vmovupd ymm5, [r10 + rsi]
    vmulpd ymm4, ymm2
    vmulpd ymm5, ymm3
    vaddpd ymm4, ymm5
    vaddpd ymm4, ymm4, [rax + rsi]
    vmovupd [rax + rsi], ymm4
    add rsi, 32
    dec eax
    jnz .s1_vec

.s1_scalar:
    and edi, 3
    test edi, edi
    jz .s1_next_row

.s1_scalar_loop:
    movsd xmm4, [r8 + rsi]
    mulsd xmm4, xmm2
    movsd xmm5, [r10 + rsi]
    mulsd xmm5, xmm3
    addsd xmm4, xmm5
    addsd xmm4, [rax + rsi]
    movsd [rax + rsi], xmm4
    add rsi, 8
    dec edi
    jnz .s1_scalar_loop

.s1_next_row:
    inc r14
    cmp r14, r15
    je .s1_done
    mov rdi, r15
    shl rdi, 3
    add rax, rdi
    jmp .s1_outer

.s1_done:

    // ============================================================
    // STEP 2: x[i] += z[i]
    // ============================================================
    mov rdi, r15
    mov eax, edi
    and eax, -4
    shrl eax, 2
    xor rsi, rsi

    test eax, eax
    jz .s2_scalar

.s2_vec:
    vaddpd ymm4, [rbx + rsi], [r13 + rsi]
    vmovupd [rbx + rsi], ymm4
    add rsi, 32
    dec eax
    jnz .s2_vec

.s2_scalar:
    and edi, 3
    test edi, edi
    jz .s2_done

.s2_scalar_loop:
    addsd [rbx + rsi], [r13 + rsi]
    add rsi, 8
    dec edi
    jnz .s2_scalar_loop

.s2_done:

    // ============================================================
    // STEP 3: x[i] += beta * y[j] * A[j*n+i]  (summed over j)
    // Equivalent: for each row j, x += (beta*y[j]) * A[j][0..n-1]
    // ============================================================
    xor r14, r14
    mov rax, rdx

.s3_outer:
    movsd xmm4, [r12 + r14*8]
    mulsd xmm4, xmm1
    vbroadcastsd ymm4, xmm4

    mov rdi, r15
    mov eax, edi
    and eax, -4
    shrl eax, 2
    xor rsi, rsi

    test eax, eax
    jz .s3_scalar

.s3_vec:
    vmulpd ymm5, [rax + rsi], ymm4
    vaddpd ymm5, ymm5, [rbx + rsi]
    vmovupd [rbx + rsi], ymm5
    add rsi, 32
    dec eax
    jnz .s3_vec

.s3_scalar:
    and edi, 3
    test edi, edi
    jz .s3_next_row

.s3_scalar_loop:
    movsd xmm5, [rax + rsi]
    mulsd xmm5, xmm4
    addsd [rbx + rsi], xmm5
    add rsi, 8
    dec edi
    jnz .s3_scalar_loop

.s3_next_row:
    inc r14
    cmp r14, r15
    je .s3_done
    mov rdi, r15
    shl rdi, 3
    add rax, rdi
    jmp .s3_outer

.s3_done:

    // ============================================================
    // STEP 4: w[i] += alpha * dot(A[i*n..], x)
    // ============================================================
    xor r14, r14
    mov rax, rdx

.s4_outer:
    vxorpd ymm4, ymm4, ymm4

    mov rdi, r15
    mov eax, edi
    and eax, -4
    shrl eax, 2
    xor rsi, rsi

    test eax, eax
    jz .s4_scalar

.s4_vec:
    vmovupd ymm5, [rax + rsi]
    vmulpd ymm5, ymm5, [rbx + rsi]
    vaddpd ymm4, ymm4, ymm5
    add rsi, 32
    dec eax
    jnz .s4_vec

.s4_scalar:
    and edi, 3
    test edi, edi
    jz .s4_reduce

.s4_scalar_loop:
    movsd xmm5, [rax + rsi]
    mulsd xmm5, [rbx + rsi]
    addsd xmm4, xmm5
    add rsi, 8
    dec edi
    jnz .s4_scalar_loop

    // Horizontal reduction: ymm4=[a,b,c,d] -> a+b+c+d
.s4_reduce:
    vmovhlps xmm5, ymm4
    haddpd xmm5, xmm5
    haddpd xmm4, xmm4
    addsd xmm4, xmm5

    mulsd xmm4, xmm0
    addsd [r11 + r14*8], xmm4

    inc r14
    cmp r14, r15
    je .done
    mov rdi, r15
    shl rdi, 3
    add rax, rdi
    jmp .s4_outer

.done:
    pop rax
    pop r15
    pop r14
    pop rsi
    pop rbp
    ret

.size gemver, .-gemver
