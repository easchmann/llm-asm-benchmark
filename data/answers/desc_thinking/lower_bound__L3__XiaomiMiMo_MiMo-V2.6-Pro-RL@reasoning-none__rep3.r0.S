.intel_syntax noprefix
.text
.globl lower_bound
.type lower_bound, @function

lower_bound:
    push r12
    push r13
    push r14
    
    mov r12d, 255
    movq r13, r12
    vmovq xmm0, r13
    vinserti128 ymm11, ymm11, xmm0, 0
    vpermq ymm11, ymm11, 0
    movabs r14, 0x3fffffffffffffff
    
    vmovq xmm0, r14
    vinserti128 ymm12, ymm12, xmm0, 0
    vpermq ymm12, ymm12, 0
    
    lea rcx, [rdi - 1]
    lea rdx, [rcx + 1]
    mov rax, rdx
    shr rax, 1
    
    add rsi, rax
    add rsi, rax
    add rsi, rax
    add rsi, rax
    add rsi, rax
    add rsi, rax
    add rsi, rax
    add rsi, rax
    
    lea rsi, [rsi + rcx * 8]
    
    cmp rdi, 1024
    jl .scalar_setup
    
    vmovq xmm0, rdi
    vpbroadcastq ymm5, xmm0
    vpxor ymm6, ymm6, ymm6
    vpor ymm5, ymm5, ymm12
    
    vpbroadcastq ymm7, rdx
    vpor ymm7, ymm7, ymm11
    
    movabs rax, 0x6666666666666666
    vmovq xmm0, rax
    vinserti128 ymm8, ymm8, xmm0, 0
    vpermq ymm8, ymm8, 0
    
    movabs rax, 0x2222222222222222
    vmovq xmm0, rax
    vinserti128 ymm9, ymm9, xmm0, 0
    vpermq ymm9, ymm9, 0
    
    movabs rax, 0x1111111111111111
    vmovq xmm0, rax
    vinserti128 ymm10, ymm10, xmm0, 0
    vpermq ymm10, ymm10, 0

    mov r8, rdx
    shr r8, 1
    lea r9, [rsi + r8 * 4]
    add r9, r9
    add r9, r9
    add r9, r9
    add r9, r9
    add r9, r9
    add r9, r9
    add r9, r9
    add r9, r9
    add r9, r9

    xor eax, eax

.vs:
    cmp rax, rcx
    jge .vs_end
    
    vpcmpeqq ymm4, ymm5, ymm6
    vpcmpeqq ymm3, ymm7, ymm6
    vpxor ymm3, ymm3, ymm4
    
    vpsrlq ymm4, ymm4, 63
    vpmullw ymm4, ymm4, ymm8
    vpaddq ymm5, ymm5, ymm4
    
    vpsrlq ymm3, ymm3, 63
    vpmullw ymm3, ymm3, ymm8
    vpaddq ymm7, ymm7, ymm3
    
    vpsrlq ymm1, ymm5, 62
    vpxor ymm1, ymm1, ymm9
    vpaddw ymm1, ymm1, ymm10
    vpsllw ymm1, ymm1, 2
    vpmullw ymm4, ymm4, ymm1
    vpaddq ymm5, ymm5, ymm4
    
    vpsrlq ymm1, ymm7, 62
    vpxor ymm1, ymm1, ymm9
    vpaddw ymm1, ymm1, ymm10
    vpsllw ymm1, ymm1, 2
    vpmullw ymm3, ymm3, ymm1
    vpaddq ymm7, ymm7, ymm3
    
    vpsrlq ymm1, ymm5, 62
    vpxor ymm1, ymm1, ymm9
    vpaddw ymm1, ymm1, ymm10
    vpsllw ymm1, ymm1, 2
    vpmullw ymm4, ymm4, ymm1
    vpaddq ymm5, ymm5, ymm4
    
    vpsrlq ymm1, ymm7, 62
    vpxor ymm1, ymm1, ymm9
    vpaddw ymm1, ymm1, ymm10
    vpsllw ymm1, ymm1, 2
    vpmullw ymm3, ymm3, ymm1
    vpaddq ymm7, ymm7, ymm3
    
    vpsrlq ymm4, ymm5, 63
    vpmullw ymm4, ymm4, ymm8
    vpaddq ymm5, ymm5, ymm4
    
    vpsrlq ymm3, ymm7, 63
    vpmullw ymm3, ymm3, ymm8
    vpaddq ymm7, ymm7, ymm3
    
    vpsrlq ymm4, ymm5, 63
    vpsrlq ymm3, ymm7, 63
    
    vpmullw ymm2, ymm4, ymm8
    vpaddq ymm5, ymm5, ymm2
    
    vpmullw ymm2, ymm3, ymm8
    vpaddq ymm7, ymm7, ymm2

    sub r9, 80
    cmp r9, 96
    jge .vs
    
.vs_end:
    vzeroupper
    pop r14
    pop r13
    pop r12
    ret

.scalar_setup:
    vzeroupper
    pop r14
    pop r13
    pop r12
    ret

